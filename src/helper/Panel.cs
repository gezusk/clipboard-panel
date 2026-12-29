// The functions the page calls. Nothing here may throw to the page,
// and errors never include what was copied.
//
// Threads: the window's thread calls everything public. One background thread does the slow work and all
// writing. The list, held clips and flags are only used while holding "gate", and never during slow work.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Timer = System.Windows.Forms.Timer;

[assembly: ComVisible(false)]

namespace ClipboardPanel
{
    [ComVisible(true)]
    [Guid("A4E0C6D1-53B7-4F0E-8A2B-91D7C35E6F28")]
    [ProgId("ClipboardPanel.Panel")]
    [ClassInterface(ClassInterfaceType.AutoDispatch)]
    public partial class Panel // the settings are in PanelSettings.cs
    {
        private const string Done = "{}";
        private const string CantRead = "This clip can't be read";
        private const string CantSave = "Couldn't save to the disk. New clips may be lost at the next restart.";
        private const int NoticeSeconds = 10;
        private const int StopMs = 3000;
        private const int WatchMs = 15;     // how often a pressed button, or a program coming back, is looked at
        private const int CopiedMs = 600;   // how long a copied clip flashes
        private static readonly string[] TabNames = { "text", "media", "files", "pinned" };
        private static readonly string Dots = new string('\u2022', 12);

        [ComVisible(false)] public readonly Recorder Recorder = new Recorder();
        [ComVisible(false)] public TimeSpan ClockShift; // lets tests move time along
        [ComVisible(false)] public readonly Opener Opener = new Opener();
        [ComVisible(false)] public readonly Preview Preview;
        [ComVisible(false)] public readonly Hotkey Hotkey = new Hotkey();
        [ComVisible(false)] public readonly Paster Paster = new Paster();

        // What the panel can't do in a test. Tests replace these.
        [ComVisible(false)] public Func<string, string[], bool[], int> PickFromMenu = PopupMenu.Pick;
        [ComVisible(false)] public Func<string, string, string, string> AskText = InputBox.Ask;
        [ComVisible(false)] public Func<Point> Pointer = () => Cursor.Position;
        [ComVisible(false)] public Func<bool> LeftDown = ClipboardPanel.Press.MainButtonDown;
        [ComVisible(false)] public Action<DataObject> DoDrag;
        [ComVisible(false)] public Func<IntPtr, bool> BringToFront = Native.SetForegroundWindow;
        [ComVisible(false)] public Func<IntPtr> InFrontNow = Native.GetForegroundWindow;

        private readonly object gate = new object();
        private Store store;
        private History history;
        private Thread worker;
        private FileCheck files;
        private Timer timer, pressTimer, pasteTimer;
        private readonly Timer menuTimer = new Timer { Interval = 1 };
        private Press press;              // the press being watched, and what it was on
        private string pressed, pressedPart;
        private string copied;            // the clip that's flashing
        private DateTime copiedUntil;
        private string ready;             // the clip on the clipboard now, which Ctrl+V would paste
        private int changes;              // how often the clipboard has changed
        private bool dragging;            // one of the panel's own clips is being dragged
        private Queue<Action> jobs;
        private Dictionary<string, Payload> held; // clips not on disk: password-like, or couldn't be saved
        private List<string> doomed;              // files to delete once the list no longer has them
        private int arrivals;                     // new clips since the start, and the tab of the latest
        private string arrivedIn = "";
        private Action nextMenu;
        private bool stopped;               // it has closed. Before it has opened the clips, it's neither this nor running
        private bool menuOpen;
        private string notice = "";
        private DateTime noticeUntil, nextTidy, nextSaveTry, today;
        private bool running, paused, dirty, closing;
        private int extra; // changes the list itself doesn't count
        private Index index;                      // what each clip says, for searching
        private Query query;
        private readonly Query choices = new Query(); // what's lit in the filter box, until Apply
        private HashSet<string> found;            // the clips that match, and what that was worked out from
        private string foundFor;
        private int filterChanges;
        private IntPtr window;                    // the panel's own
        private int shortcuts;                    // how often the shortcut was pressed

        public Panel()
        {
            DoDrag = DragReally;
            Preview = new Preview(PreviewOf);
            Preview.Pointer = () => Pointer();
            Preview.Colors = () => ColorsOf(Shown);
            // These work before the clips are open too: while something else has them, the panel can still be moved, hidden and closed.
            menuTimer.Tick += delegate { OpenMenu(); };
            moveTimer.Tick += delegate { WatchMove(); };
        }

        private DateTime Now { get { return DateTime.UtcNow + ClockShift; } }

        // ---- Start and stop

        public string Start(string folder)
        {
            if (running) return Done;
            stopped = false;
            Store opened = null;
            try
            {
                if (worker != null && worker.IsAlive) throw new AlreadyOpenException(); // still finishing its last save
                opened = new Store(folder);
                State state = opened.Load();
                HashSet<string> saved = opened.Saved();
                jobs = new Queue<Action>();
                held = new Dictionary<string, Payload>();
                doomed = new List<string>();
                notice = "";
                dirty = closing = false;
                paused = state.Paused;
                extra++;
                Store s = opened;
                jobs.Enqueue(delegate { s.RemoveStrays(state); });
                Opener.Folder = Path.Combine(folder, "open");
                DateTime started = DateTime.UtcNow;
                jobs.Enqueue(delegate { Opener.ClearTemp(started, true); });
                if (!ClipFont.Ready) jobs.Enqueue(delegate
                {
                    ClipFont.GetReady();
                    lock (gate) extra++; // clips can be shown in their own fonts now
                });
                history = new History(new State { Folded = state.Folded, Clips = state.Clips.Where(c => c.PinnedAt != null || saved.Contains(c.Id)).ToList() });
                if (state.SetAside) Say("Saved clips couldn't be read. They were set aside, and a new list was started.", 3600);
                store = opened;
                index = new Index();
                query = new Query();
                foundFor = null;
                settingsFile = new SettingsFile(folder);
                walls = new Wallpaper(folder);
                painter = null;
                settings = settingsFile.Load();
                if (!settingsFile.Trusted && notice == "") Say(CantReadSettings, 3600);
                today = Now.ToLocalTime().Date;
                Tidy();
                ready = null;
                Recorder.Start(Heard, delegate { SetReady(null); Say(new ClipboardBusyException().Message, NoticeSeconds); });
                timer = new Timer { Interval = 1000 };
                timer.Tick += delegate { Tick(); };
                timer.Start();
                pressTimer = new Timer { Interval = WatchMs };
                pressTimer.Tick += delegate { WatchPress(); };
                files = new FileCheck(PathsFor, p => Opener.There(p), () => Now, delegate { lock (gate) extra++; });
                worker = new Thread(Work) { IsBackground = true, Name = "Clipboard Panel" };
                worker.Start();
                pasteTimer = new Timer { Interval = WatchMs };
                pasteTimer.Tick += delegate { WatchPaste(); };
                running = true;
                Index reading = index;
                new Thread(delegate() { ReadSaved(reading); }) { IsBackground = true, Priority = ThreadPriority.BelowNormal, Name = "Clipboard Panel search" }.Start();
                shortcutTaken = !Hotkey.Start(ShortcutPressed, settings.Shortcut, settings.ShortcutOn);
                if (shortcutTaken && notice == "") Say("The shortcut " + settings.Shortcut + UsedElsewhere, NoticeSeconds);
                return Done;
            }
            catch (Exception ex)
            {
                try { Recorder.Stop(); } catch (Exception) { }
                if (timer != null) timer.Dispose();
                timer = null;
                if (opened != null) opened.Dispose();
                return Error(ex is AlreadyOpenException ? ex.Message : "Clipboard Panel couldn't open its saved clips (" + ex.GetType().Name + ")");
            }
        }

        public void Stop()
        {
            stopped = true;
            if (!running) return;
            running = false;
            // If one of these fails, the rest still have to be done. The last one saves what isn't saved yet.
            foreach (Action step in new Action[]
            {
                () => { if (HidePage != null) HidePage(false); }, Recorder.Stop, () => timer.Dispose(), () => { StopMoving(); moveTimer.Dispose(); }, () => menuTimer.Dispose(), () => pressTimer.Dispose(), () => pasteTimer.Dispose(),
                Paster.Stop, Hotkey.Stop, () => files.Stop(), Preview.Stop, () => { if (menuOpen) PopupMenu.Close(); }, () => { if (menuOpen) InputBox.Close(); }, FinishSaving
            })
            {
                try { step(); }
                catch (Exception) { }
            }
            timer = null;
        }

        private void FinishSaving()
        {
            lock (gate)
            {
                dirty |= nextSaveTry != DateTime.MinValue;
                closing = true;
                Monitor.PulseAll(gate);
            }
            worker.Join(StopMs);
        }

        // ---- What the page shows

        public int Version()
        {
            lock (gate)
            {
                if (copied != null && Now >= copiedUntil) { copied = null; extra++; }
                return history == null ? extra : history.Version + extra;
            }
        }

        public string View(string tab, int first, int count)
        {
            return Try(delegate
            {
                lock (gate)
                {
                    DateTime now = Now;
                    Find();
                    IList<Clip> all = Matching(tab);
                    Dictionary<string, object> tabs = new Dictionary<string, object>();
                    foreach (string t in TabNames) tabs[t] = Map("count", Matching(t).Count);
                    List<object> listed = tab == "pinned" ? WithHeadings(all) : all.Cast<object>().ToList();
                    List<object> rows = listed.Skip(first).Take(count).ToList();
                    files.Show(rows.OfType<Clip>().Where(HasFiles).Select(c => c.Id));
                    object[] labels = query.Labels(now.ToLocalTime()).Select(l => (object)Map("kind", l.Key, "text", l.Value)).ToArray();
                    return Json(Map("arrivals", arrivals, "arrivedIn", arrivedIn, "paused", paused, "notice", notice, "searching", query.Any, "reading", !index.Ready, "labels", labels, "tabs", tabs, "total", listed.Count,
                        "rows", rows.Select(r => r is Clip ? RowOf((Clip)r, now) : r).ToList()));
                }
            });
        }

        // The pinned clips with a heading above each group. The clips of a folded group are left out, except while searching.
        private List<object> WithHeadings(IList<Clip> pinned)
        {
            List<object> all = new List<object>();
            string group = null;
            bool folded = false;
            foreach (Clip c in pinned)
            {
                if (c.Group != null && !SameGroup(c.Group, group))
                {
                    group = c.Group;
                    folded = !query.Any && history.IsFolded(group);
                    all.Add(Map("heading", group, "clips", pinned.Count(o => SameGroup(o.Group, group)), "folded", folded));
                }
                if (c.Group == null || !folded) all.Add(c);
            }
            return all;
        }

        private static bool SameGroup(string a, string b) { return string.Equals(a, b, StringComparison.OrdinalIgnoreCase); }

        // Works out again which clips match, but only when something has changed.
        private void Find()
        {
            DateTime local = Now.ToLocalTime();
            string now = history.Version + " " + index.Changes + " " + filterChanges + " " + local.ToShortDateString() + " " + query.Words;
            if (now == foundFor) return;
            found = query.Any ? query.Find(TabNames.SelectMany(t => history.In(t)), index, local) : null;
            foundFor = now;
        }

        private IList<Clip> Matching(string tab)
        {
            IList<Clip> all = history.In(tab);
            return found == null ? all : all.Where(c => found.Contains(c.Id)).ToList();
        }

        private object RowOf(Clip c, DateTime now)
        {
            bool secret = c.SecretUntil != null, gone = HasFiles(c) && files.IsGone(c.Id);
            bool named = c.Name != null && !secret; // the name goes on top, and the start of the contents under it
            string font = secret || named || !ClipFont.Ready ? null : ClipFont.Installed(c.Font); // it may have been uninstalled since
            string missing = c.Several ? "Can't find these files" : Opener.Missing;
            return Map("id", c.Id, "look", c.Look.ToString(), "title", secret ? Dots : named ? c.Name : c.Title, "named", named, "detail", gone ? missing : named ? c.Title : c.Detail,
                "when", When(c.LastCopied.ToLocalTime(), now.ToLocalTime()), "pinned", c.PinnedAt != null, "secret", secret,
                "secondsLeft", secret ? Math.Max(0, (int)Math.Ceiling((c.SecretUntil.Value - now).TotalSeconds)) : 0,
                "thumb", c.HasThumb, "icon", c.Icon, "tip", secret || gone ? "" : TipFor(c), "gone", gone, "copied", c.Id == copied, "ready", c.Id == ready,
                "font", font ?? "", "bold", c.Bold && !secret && !named, "italic", c.Italic && !secret && !named);
        }

        // What clicking the icon does.
        private string TipFor(Clip c)
        {
            if (c.Several || c.Look == Look.File || c.Look == Look.Folder) return "Show in File Explorer";
            string program = Opener.ProgramFor(c.Icon);
            return program == "" ? "Open" : "Open in " + program;
        }

        private static bool HasFiles(Clip c) { return c.Look != Look.Text && c.Look != Look.Link && c.Look != Look.Image; }

        // For the thread that checks files.
        private string[] PathsFor(string id) { return Opener.PathsOf(Load(id)); }

        // An icon's address, or "" when Windows has none.
        public string Icon(string key)
        {
            try
            {
                byte[] png = Opener.IconPng(key);
                return png == null ? "" : "data:image/png;base64," + Convert.ToBase64String(png);
            }
            catch (Exception) { return ""; }
        }

        public static string When(DateTime copied, DateTime now)
        {
            CultureInfo us = CultureInfo.InvariantCulture;
            if (copied.Date == now.Date) return copied.ToString("h:mm tt", us);
            if (copied.Date == now.Date.AddDays(-1)) return "Yesterday";
            return copied.ToString(copied.Year == now.Year ? "MMM d, h:mm tt" : "MMM d, yyyy", us);
        }

        public string Thumb(string id)
        {
            try
            {
                byte[] png = running ? store.LoadThumb(id) : null;
                return png == null ? "" : "data:image/png;base64," + Convert.ToBase64String(png);
            }
            catch (Exception) { return ""; }
        }

        // ---- Searching and the keyboard

        // Shows only clips with all of these words. None brings everything back.
        public string Search(string words)
        {
            return Try(delegate
            {
                lock (gate)
                {
                    query.Words = words;
                    extra++;
                }
                return Done;
            });
        }

        // Turns one filter on or off right away. See Query.Set.
        public string Filter(string kind, string value, bool on)
        {
            return ChangeFilters(delegate { query.Set(kind, value, on); });
        }

        // The filter box has its own copy of the filters. The list only changes with ApplyFilters.
        public string StartFilters() { return ChangeFilters(delegate { choices.CopyFilters(query); }); }
        public string Choose(string kind, string value, bool on) { return ChangeFilters(delegate { choices.Set(kind, value, on); }); }
        public string ClearChoices() { return ChangeFilters(delegate { choices.ClearFilters(); }); }
        public string ApplyFilters() { return ChangeFilters(delegate { query.CopyFilters(choices); }); }

        private string ChangeFilters(Action change)
        {
            return Try(delegate
            {
                lock (gate)
                {
                    try { change(); }
                    catch (ArgumentException) { throw new PanelException("That filter isn't one of the choices"); }
                    filterChanges++;
                    extra++;
                }
                return Done;
            });
        }

        // What's lit in the filter box, and the types to offer: those of the saved clips, and any that's on, so it can be turned off.
        public string FilterChoices()
        {
            return Try(delegate
            {
                lock (gate)
                {
                    DateTime local = Now.ToLocalTime();
                    Kinds offered = choices.KindsOn | query.KindsOn;
                    foreach (Clip c in TabNames.SelectMany(t => history.In(t))) offered |= index.KindsOf(c.Id);
                    return Json(Map("offered", Query.TypesIn(offered), "date", choices.DateLabel(local), "first", choices.First, "last", choices.Last, "types", choices.TypesOn, "from", choices.Program,
                        "today", local.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)));
                }
            });
        }

        // A menu of the programs that saved clips came from.
        public string PickProgram()
        {
            return Try(delegate
            {
                ShowSoon(delegate
                {
                    List<string> names;
                    lock (gate) names = TabNames.SelectMany(t => history.In(t)).Select(c => Query.ProgramName(c.Source)).Distinct(StringComparer.OrdinalIgnoreCase).OrderBy(n => n, StringComparer.CurrentCultureIgnoreCase).ToList();
                    names.Insert(0, "Any program");
                    int choice = PickFromMenu(null, names.ToArray(), null);
                    if (choice >= 0) Choose("from", choice == 0 ? "" : names[choice], choice > 0);
                });
                return Done;
            });
        }

        // Reads what the saved clips say, newest first, on a thread of its own.
        private void ReadSaved(Index into)
        {
            try
            {
                List<Clip> saved;
                lock (gate) saved = TabNames.SelectMany(t => history.In(t)).OrderByDescending(c => c.LastCopied).ToList();
                foreach (Clip c in saved)
                {
                    if (!running || index != into) return;
                    Payload p = null;
                    try { if (c.Look != Look.Image) p = Load(c.Id); } // a picture has no words of its own
                    catch (Exception) { }
                    lock (gate) if (!into.Has(c.Id) && history.Find(c.Id) != null) into.Put(c, p);
                }
            }
            catch (Exception) { }
            lock (gate)
            {
                into.Ready = true;
                extra++;
            }
        }

        // The page hands over its document once, which is how the helper learns which window is the panel's.
        public void Attach(object document)
        {
            try
            {
                IntPtr inner;
                ((IOleWindow)document).GetWindow(out inner);
                window = GetAncestor(inner, 2); // the outermost one
            }
            catch (Exception) { window = IntPtr.Zero; }
        }

        // Whether keys go to the panel now.
        public bool InFront()
        {
            try
            {
                IntPtr now = InFrontNow();
                if (window != IntPtr.Zero) return GetAncestor(now, 3) == GetAncestor(window, 3);
                uint process;
                Native.GetWindowThreadProcessId(now, out process);
                return process == Native.GetCurrentProcessId();
            }
            catch (Exception) { return false; }
        }

        // How often the shortcut has been pressed. The page asks many times a second and puts the cursor in the search box.
        public int Shortcut() { return shortcuts; }

        private void ShortcutPressed()
        {
            if (menuOpen) return;
            Preview.Close();
            BringToFront(window);
            shortcuts++;
        }

        // The search box was clicked, so typing should go to the panel.
        public string Type()
        {
            return Try(delegate
            {
                if (!InFront()) BringToFront(window);
                return Done;
            });
        }

        // Back to the program that was in use.
        public string Leave()
        {
            return Try(delegate
            {
                Paster.BringBack(Recorder.LastWindow);
                return Done;
            });
        }

        // Copies the clip, goes back to the program that was in use, and pastes it there.
        public string Paste(string id, bool plain)
        {
            return Try(delegate
            {
                if (Paster.Busy) return Done; // Enter is being held down
                PutOnClipboard(id, plain ? (Func<Payload, string, bool, DataObject>)Recorder.BuildPlain : Recorder.Build);
                Paster.Begin(Recorder.LastWindow, DateTime.UtcNow);
                pasteTimer.Start();
                return Done;
            });
        }

        private void WatchPaste()
        {
            Try(delegate
            {
                Paster.Outcome outcome = Paster.Look(DateTime.UtcNow);
                if (!Paster.Busy) pasteTimer.Stop();
                if (outcome == Paster.Outcome.CantPaste) Say("Press Ctrl+V to paste", NoticeSeconds);
                return Done;
            });
        }

        // ---- What the page can do

        // The page passes on every left press on a clip. Whether it's a click or a drag is decided here.
        public string Press(string id, string part)
        {
            return Try(delegate
            {
                lock (gate) Need(id);
                if (part != "row" && part != "icon") throw new ArgumentException("Unknown part.");
                Preview.Close();
                pressed = id;
                pressedPart = part;
                press = new Press(Pointer());
                pressTimer.Start();
                return Done;
            });
        }

        private void WatchPress()
        {
            Try(delegate
            {
                Press.Outcome outcome = press.Look(LeftDown(), Pointer());
                if (outcome == ClipboardPanel.Press.Outcome.Waiting) return Done;
                pressTimer.Stop();
                if (outcome == ClipboardPanel.Press.Outcome.Drag) return DragOut(pressed);
                return pressedPart == "icon" ? Open(pressed) : Copy(pressed);
            });
        }

        public string Copy(string id) { return CopyAs(id, Recorder.Build); }

        public string CopyPlain(string id) { return CopyAs(id, Recorder.BuildPlain); }

        private string CopyAs(string id, Func<Payload, string, bool, DataObject> build)
        {
            return Try(delegate
            {
                PutOnClipboard(id, build);
                Recorder.ReturnFocus();
                return Done;
            });
        }

        private void PutOnClipboard(string id, Func<Payload, string, bool, DataObject> build)
        {
            bool secret;
            lock (gate) secret = Need(id).SecretUntil != null;
            DataObject data = build(Load(id), id, secret);
            try { Recorder.WriteClipboard(data); }
            catch (Exception) { throw new ClipboardBusyException(); }
            lock (gate)
            {
                SetReady(id);
                history.Touch(id, Now);
                copied = id;
                copiedUntil = Now.AddMilliseconds(CopiedMs);
                Save();
            }
        }

        public string Open(string id)
        {
            return Try(delegate
            {
                Clip c = NeedOpenable(id);
                InBackground(delegate { Opener.Open(c, Load(id)); });
                return Done;
            });
        }

        public string OpenWith(string id)
        {
            return Try(delegate
            {
                Clip c = NeedOpenable(id);
                if (c.Look != Look.Link)
                {
                    InBackground(delegate { Opener.OpenWith(c, Load(id)); });
                    return Done;
                }
                // Windows' Open With window is for files, so links get a list of the browsers.
                Browser[] browsers = Opener.Browsers();
                int choice = PickFromMenu("Open With", browsers.Select(b => b.Name).ToArray(), null);
                if (choice >= 0) InBackground(delegate { Opener.OpenLinkWith(browsers[choice], Load(id)); });
                return Done;
            });
        }

        private Clip NeedOpenable(string id)
        {
            lock (gate)
            {
                Clip c = Need(id).Copy();
                if (c.SecretUntil != null) throw new PanelException("Keep this clip before opening it");
                return c;
            }
        }

        // Opening can wait on a network drive or a slow program, so each gets a thread of its own.
        private void InBackground(Action open)
        {
            Thread t = new Thread(delegate()
            {
                try { open(); }
                catch (PanelException ex) { Say(ex.Message, NoticeSeconds); }
                catch (InvalidDataException) { Say(CantRead, NoticeSeconds); }
                catch (Exception) { Say("Couldn't open this clip", NoticeSeconds); }
            });
            t.IsBackground = true;
            t.SetApartmentState(ApartmentState.STA); // Windows' own windows need this
            t.Start();
        }

        // Drags a clip to another program. Files are only ever copied, never moved.
        private string DragOut(string id)
        {
            Clip c;
            lock (gate) c = Need(id).Copy();
            if (HasFiles(c) && files.IsGone(id)) throw new PanelException(Opener.Missing);
            Payload p = Load(id);
            DataObject data = Recorder.Build(p, id, c.SecretUntil != null);
            // File Explorer and most programs only accept a picture as a file.
            if (c.Look == Look.Image) data.SetData(DataFormats.FileDrop, false, new[] { Opener.TempCopy(c, p) });
            dragging = true;
            try { DoDrag(data); }
            finally { dragging = false; }
            return Done;
        }

        // Something dropped on the page: text, or full locations on separate lines. It's kept even while paused, because
        // it was done on purpose. A clip of the panel's own that lands back on it changes nothing.
        public string Drop(string text, string locations)
        {
            return Try(delegate
            {
                if (dragging) return Done;
                string[] paths = (locations ?? "").Split('\n').Where(Opener.IsFullPath).ToArray();
                DataObject data = new DataObject();
                if (paths.Length > 0) data.SetData(DataFormats.FileDrop, false, paths);
                else if (!string.IsNullOrEmpty(text)) data.SetData(DataFormats.UnicodeText, false, text);
                else throw new PanelException("Only text, links and files can be dropped here");
                Capture c = Recorder.Read(data, "", true);
                if (c.Skip == Skip.TooLarge) throw new PanelException("Too large to keep");
                if (c.Skip != Skip.None) return Done;
                lock (gate) TakeIn(c);
                return Done;
            });
        }

        // The mouse is on this clip now, or on none if it's empty.
        public string Hover(string id)
        {
            return Try(delegate
            {
                Preview.Hover(menuOpen || dragging ? "" : id);
                return Done;
            });
        }

        // For the preview's own thread. Null when there's nothing more to show.
        private PreviewContents PreviewOf(string id)
        {
            Clip c;
            lock (gate)
            {
                c = history.Find(id);
                if (c == null || c.SecretUntil != null) return null;
                c = c.Copy();
            }
            return Preview.Contents(c, Load(id));
        }

        private void DragReally(DataObject data)
        {
            Application.OleRequired();
            using (Control from = new Control())
            {
                from.QueryContinueDrag += delegate(object o, QueryContinueDragEventArgs e)
                {
                    e.Action = !running || e.EscapePressed ? DragAction.Cancel : LeftDown() ? DragAction.Continue : DragAction.Drop;
                };
                from.DoDragDrop(data, DragDropEffects.Copy);
            }
        }

        public string Pin(string id, bool on)
        {
            return Try(delegate
            {
                lock (gate)
                {
                    Need(id);
                    if (on) PinNow(id);
                    else history.Pin(id, false, Now);
                    Save();
                }
                return Done;
            });
        }

        public string Keep(string id)
        {
            return Try(delegate
            {
                lock (gate)
                {
                    Need(id);
                    history.Keep(id);
                    Save();
                }
                return Done;
            });
        }

        // A pinned clip is deleted only after a yes.
        public string Delete(string id)
        {
            return Try(delegate
            {
                lock (gate)
                {
                    Preview.Close();
                    if (Need(id).PinnedAt == null) Forget(history.Remove(id));
                    else ShowSoon(delegate { DeletePinned(id); });
                }
                return Done;
            });
        }

        // The clip's right-click menu.
        public string Menu(string id)
        {
            return Try(delegate
            {
                lock (gate) Need(id);
                Preview.Close();
                ShowSoon(delegate { ClipMenu(id); });
                return Done;
            });
        }

        // Menus open once the page has finished with the click.
        private void ShowSoon(Action menu)
        {
            nextMenu = menu;
            menuTimer.Start();
        }

        private void OpenMenu()
        {
            TryAlways(delegate
            {
                menuTimer.Stop();
                if (menuOpen) return Done;
                menuOpen = true;
                Preview.Close();
                try { nextMenu(); }
                finally { menuOpen = false; }
                return Done;
            });
        }

        private void ClipMenu(string id)
        {
            Clip c;
            lock (gate) c = Need(id).Copy();
            bool pinned = c.PinnedAt != null, secret = c.SecretUntil != null;
            List<string> items = new List<string> { "Open", "Open With...", "Copy", "Copy as plain text", pinned ? "Unpin" : "Pin", "Name..." };
            if (secret) items.Insert(0, "Keep");
            const string move = "Move to group\n";
            List<string> groups;
            lock (gate) groups = history.Groups.ToList();
            int firstGroup = items.Count, noGroup = firstGroup + groups.Count; // told apart by place, because a group can have any name
            items.AddRange(groups.Select(g => move + g));
            items.AddRange(new[] { move + "No group", move + "New group...", "Delete" });
            bool noOpenWith = secret || c.Several || c.Look == Look.Folder || (HasFiles(c) && files.IsGone(id)) || (c.Look == Look.Link && Opener.Browsers().Length == 0);
            bool[] gray = items.Select(i => (i == "Open" && secret) || (i == "Open With..." && noOpenWith) || (i == "Copy as plain text" && c.Look == Look.Image) || (secret && (i == "Name..." || i.StartsWith(move)))).ToArray();
            gray[c.Group == null ? noGroup : firstGroup + groups.FindIndex(g => SameGroup(g, c.Group))] = true;
            int choice = PickFromMenu(null, items.ToArray(), gray);
            string chosen = choice < 0 ? "" : items[choice];
            if (chosen == "Name...") Name(id);
            if (choice >= firstGroup && choice < noGroup) Move(id, groups[choice - firstGroup]);
            if (choice == noGroup) Move(id, "");
            if (choice == noGroup + 1) MoveToNew(id);
            if (chosen == "Keep") Keep(id);
            if (chosen == "Open") Open(id);
            if (chosen == "Open With...") OpenWith(id);
            if (chosen == "Copy") Copy(id);
            if (chosen == "Copy as plain text") CopyPlain(id);
            if (chosen == "Pin" || chosen == "Unpin") Pin(id, !pinned);
            if (chosen == "Delete" && !pinned) Delete(id);
            if (chosen == "Delete" && pinned) DeletePinned(id);
        }

        // ---- Names and groups

        // Asks for a name. An empty one goes back to showing the contents. A clip that's named is worth keeping, so it's pinned.
        private void Name(string id)
        {
            string now;
            lock (gate) now = Need(id).Name ?? "";
            string name = AskText("Name this clip", "Name:", now);
            if (name == null || !running) return;
            name = InputBox.Clean(name);
            lock (gate)
            {
                Need(id);
                history.Name(id, name);
                if (name != "") PinNow(id);
                Save();
            }
        }

        private void Move(string id, string group)
        {
            lock (gate)
            {
                Need(id);
                PinNow(id);
                history.Move(id, group);
                Save();
            }
        }

        private void MoveToNew(string id)
        {
            string group = InputBox.Clean(AskText("New group", "Group name:", ""));
            if (group != "" && running) Move(id, group);
        }

        private void PinNow(string id)
        {
            history.Pin(id, true, Now); // does nothing if it's pinned already
        }

        // Folds a group closed or opens it. While searching, every group with matches is open.
        public string Fold(string group)
        {
            return Try(delegate
            {
                lock (gate)
                {
                    group = NeedGroup(group);
                    if (query.Any) return Done;
                    history.Fold(group);
                    Save();
                }
                return Done;
            });
        }

        // The right-click menu of a group's heading.
        public string GroupMenu(string group)
        {
            return Try(delegate
            {
                lock (gate) group = NeedGroup(group);
                ShowSoon(delegate
                {
                    int choice = PickFromMenu(null, new[] { "Rename...", "Ungroup clips" }, null);
                    if (choice < 0) return;
                    string name = choice == 1 ? "" : InputBox.Clean(AskText("Rename group", "Group name:", group));
                    if (!running || (choice == 0 && name == "")) return;
                    lock (gate)
                    {
                        history.Rename(NeedGroup(group), name);
                        Save();
                    }
                });
                return Done;
            });
        }

        private string NeedGroup(string group)
        {
            string found = history.Groups.FirstOrDefault(g => SameGroup(g, group));
            if (found == null) throw new PanelException("That group is no longer here");
            return found;
        }

        private void DeletePinned(string id)
        {
            if (PickFromMenu("Delete this pinned clip?", new[] { "Delete", "Cancel" }, null) != 0 || !running) return;
            lock (gate) Forget(history.Remove(id));
        }

        public string Pause(bool on)
        {
            return Try(delegate
            {
                lock (gate)
                {
                    paused = on;
                    extra++;
                    Save();
                }
                return Done;
            });
        }

        // Once a second: password-like clips, notices, midnight, and hourly clearing.
        [ComVisible(false)]
        public void Tick()
        {
            try
            {
                lock (gate)
                {
                    DateTime now = Now;
                    if (history.HasSecrets) { extra++; Forget(history.Tidy(now, settings, settingsFile.Trusted)); }
                    if (now >= nextTidy) Tidy();
                    if (notice != "" && now >= noticeUntil) { notice = ""; extra++; }
                    if (now.ToLocalTime().Date != today) { today = now.ToLocalTime().Date; extra++; }
                    if (nextSaveTry != DateTime.MinValue && now >= nextSaveTry) Save();
                }
            }
            catch (Exception) { }
        }

        // ---- Helpers. The ones that use the list are called while holding the gate.

        private Clip Need(string id)
        {
            Clip c = history.Find(id);
            if (c == null) throw new PanelException("That clip is no longer here");
            return c;
        }

        // The clip's contents, from memory or the disk. Not for use while holding the gate.
        private Payload Load(string id)
        {
            Payload p;
            lock (gate) held.TryGetValue(id, out p);
            return p ?? store.LoadClip(id);
        }

        private void Save()
        {
            dirty = true;
            Monitor.PulseAll(gate);
        }

        private void Tidy()
        {
            lock (gate)
            {
                DateTime now = Now;
                if (now >= nextTidy)
                {
                    nextTidy = now.AddHours(1);
                    jobs.Enqueue(delegate { Opener.ClearTemp(now, false); });
                    Monitor.PulseAll(gate);
                }
                Forget(history.Tidy(now, settings, settingsFile.Trusted));
            }
        }

        private void Forget(IList<string> ids)
        {
            if (ids.Count == 0) return;
            foreach (string id in ids)
            {
                held.Remove(id);
                index.Remove(id);
            }
            doomed.AddRange(ids);
            Save();
        }

        private void Say(string text, int seconds)
        {
            lock (gate)
            {
                notice = text;
                noticeUntil = Now.AddSeconds(seconds);
                extra++;
            }
        }

        private string Try(Func<string> action) { return running ? TryAlways(action) : Error("Clipboard Panel isn't running"); }

        // For what doesn't need the clips: moving the panel, and its own menu.
        private string TryAlways(Func<string> action)
        {
            if (stopped) return Error("Clipboard Panel isn't running");
            string message;
            try { return action(); }
            catch (PanelException ex) { message = ex.Message; }
            catch (ClipboardBusyException ex) { message = ex.Message; }
            catch (InvalidDataException) { message = CantRead; }
            catch (Exception ex) { message = "Something went wrong (" + ex.GetType().Name + ")"; }
            Say(message, NoticeSeconds);
            return Error(message);
        }

        private static Dictionary<string, object> Map(params object[] pairs)
        {
            Dictionary<string, object> d = new Dictionary<string, object>();
            for (int i = 0; i < pairs.Length; i += 2) d[(string)pairs[i]] = pairs[i + 1];
            return d;
        }

        [ComImport, Guid("00000114-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IOleWindow { void GetWindow(out IntPtr window); }

        [DllImport("user32.dll")] private static extern IntPtr GetAncestor(IntPtr window, uint which);

        private static string Json(object o) { return new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.Serialize(o); }
        private static string Error(string message) { return Json(Map("error", message)); }

        // ---- Recording

        // The clipboard has changed. Null when it holds something the panel doesn't have.
        private int SetReady(string id)
        {
            lock (gate)
            {
                if (ready != id) extra++;
                ready = id;
                return ++changes;
            }
        }

        private void Heard(Capture c)
        {
            if (c.Skip == Skip.Own) return;
            c.Number = SetReady(null); // until it's known which clip it is
            if (c.Skip == Skip.TooLarge && !paused) Say("Too large to keep", NoticeSeconds);
            if (c.Skip != Skip.None) return;
            lock (gate)
            {
                if (!paused) TakeIn(c);
            }
        }

        private void TakeIn(Capture c)
        {
            c.At = Now;
            jobs.Enqueue(delegate { Record(c); });
            Monitor.PulseAll(gate);
        }

        // Background thread.
        private void Record(Capture c)
        {
            Recorder.Finish(c);
            if (c.Skip == Skip.TooLarge) Say("Too large to keep", NoticeSeconds);
            if (c.Skip != Skip.None) return;

            Clip clip = c.Clip;
            bool secret = clip.SecretUntil != null, pinned = false;
            lock (gate)
            {
                Clip same = history.Same(clip.Hash);
                if (same != null)
                {
                    clip.Id = same.Id;
                    pinned = same.PinnedAt != null;
                    if (same.SecretUntil == null) secret = false; // already kept
                }
                if (secret) held[clip.Id] = c.Payload;
            }
            bool unsaved = false;
            if (!secret && !pinned)
            {
                try { store.SaveClip(clip.Id, c.Payload, c.Thumb); }
                catch (Exception) { unsaved = true; }
            }
            lock (gate)
            {
                if (unsaved)
                {
                    held[clip.Id] = c.Payload;
                    Say(CantSave, NoticeSeconds);
                }
                doomed.Remove(clip.Id);
                files.Forget(clip.Id);
                Clip added = history.Add(clip, c.At);
                if (!pinned || !index.Has(added.Id)) index.Put(added, c.Payload); // a pinned clip keeps the contents it was pinned with
                if (c.Number == changes) ready = added.Id; // unless something else has been copied since
                if (query.Filtering && !query.MatchesFilters(added, index, Now.ToLocalTime()))
                {
                    if (!unsaved) Say("New clip kept, but hidden by a filter", NoticeSeconds);
                }
                else
                {
                    arrivals++;
                    arrivedIn = added.PinnedAt != null ? "pinned" : added.Tab.ToString().ToLowerInvariant();
                }
                Tidy();
                Save();
            }
        }

        // The background thread: every waiting job, then the list, then files the list no longer needs, then clips that are only
        // in memory but may go to the disk: one that couldn't be written before, or that was just kept or pinned.
        private void Work()
        {
            try
            {
                for (; ; )
                {
                    Action job = null;
                    State save = null;
                    List<string> remove = null;
                    KeyValuePair<string, Payload>[] unsaved = null;
                    lock (gate)
                    {
                        while (jobs.Count == 0 && !dirty && !closing) Monitor.Wait(gate);
                        if (jobs.Count > 0) job = jobs.Dequeue();
                        else if (dirty)
                        {
                            save = history.Snapshot(paused);
                            remove = doomed;
                            doomed = new List<string>();
                            unsaved = held.Where(h => { Clip c = history.Find(h.Key); return c != null && c.SecretUntil == null; }).ToArray();
                            dirty = false;
                            nextSaveTry = DateTime.MinValue;
                        }
                        else break;
                    }
                    try
                    {
                        if (job != null) { job(); continue; }
                        store.SaveList(save);
                        foreach (string id in remove) store.Delete(id);
                        foreach (KeyValuePair<string, Payload> clip in unsaved)
                        {
                            store.SaveClip(clip.Key, clip.Value, null);
                            lock (gate) held.Remove(clip.Key);
                        }
                        lock (gate) if (notice == CantSave) { notice = ""; extra++; }
                    }
                    catch (Exception)
                    {
                        Say(CantSave, NoticeSeconds);
                        lock (gate)
                        {
                            if (remove != null) doomed.AddRange(remove);
                            nextSaveTry = Now.AddSeconds(30);
                        }
                    }
                }
            }
            catch (Exception) { }
            finally { store.Dispose(); }
        }
    }

    internal class PanelException : Exception
    {
        public PanelException(string message) : base(message) { }
    }
}
