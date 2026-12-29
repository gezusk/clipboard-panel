// The panel's window: the page, and behind it the see-through picture. It does here what the sidebar did for the gadget:
// moving, staying on top, rounded corners, and coming back to a screen when one goes away.
using System;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace ClipboardPanel
{
    public class PanelWindow : Form
    {
        // Tests replace it. The usable part of every screen, the main one first.
        public Func<Rectangle[]> Screens = () => Screen.AllScreens.OrderBy(s => s.Primary ? 0 : 1).Select(s => s.WorkingArea).ToArray();

        public readonly Panel Panel;
        public readonly PageBrowser Page;
        public readonly PictureWindow Picture = new PictureWindow();
        private readonly string pageFolder;
        private readonly Timer desktopTimer = new Timer { Interval = 100 };
        private readonly Native.WinEventProc onForeground; // kept so it isn't collected while Windows uses it
        private IntPtr hook;
        private Spot spot;
        public Icon SmallIcon;
        public SettingsWindow SettingsNow { get; private set; } // while it's open
        private bool covered;         // the page can't be seen, because the picture is showing
        private bool raised;          // in front of the desktop for now
        private int desktopLooks;
        private int edge = -1;
        private bool finished;

        public PanelWindow(Panel panel, string pageFolder)
        {
            Panel = panel;
            this.pageFolder = pageFolder;
            spot = Spot.Load(panel.DataFolder);
            Text = "Clipboard Panel";
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            MinimumSize = Size.Empty;
            BackColor = Color.FromArgb(0x1d, 0x25, 0x2d);
            Size = new Size(Settings.UsualWidth, Settings.UsualHeight);
            onForeground = delegate(IntPtr h, uint e, IntPtr w, int o, int c, uint t, uint ms) { NewFront(w); };
            desktopTimer.Tick += delegate { LookAtDesktop(); };

            panel.PageFolder = pageFolder;
            panel.RoomFor = () => Room;
            panel.PlaceNow = () => Location;
            panel.MoveTo = MovedTo;
            panel.SizeTo = SizedTo;
            panel.ShowPicture = ShowPicture;
            panel.HidePage = Cover;
            panel.Lock(spot.Locked);
            Func<IntPtr, bool> front = panel.BringToFront;
            panel.BringToFront = delegate(IntPtr w)
            {
                ShowPanel();
                return front(w);
            };

            IntPtr made = Picture.Handle;
            Owner = Picture;
            Page = new PageBrowser { Dock = DockStyle.Fill, ObjectForScripting = panel };
            Page.DocumentCompleted += delegate { Page.TakeDrops((text, files) => panel.Drop(text, string.Join("\n", files))); };
            Controls.Add(Page);
        }

        // ---- Opening and closing

        public void Open()
        {
            Settle();
            Show();
            SetOnTop(spot.OnTop);
            Page.Open(Path.Combine(pageFolder, "main.html"));
            hook = Native.SetWinEventHook(3, 3, IntPtr.Zero, onForeground, 0, 0, 0); // EVENT_SYSTEM_FOREGROUND
        }

        // Saves what isn't saved yet. Windows may not wait for more than this when it shuts down.
        protected override void OnFormClosed(FormClosedEventArgs e)
        {
            Finish();
            base.OnFormClosed(e);
        }

        public void Finish()
        {
            if (finished) return;
            finished = true;
            if (hook != IntPtr.Zero) Native.UnhookWinEvent(hook);
            hook = IntPtr.Zero;
            desktopTimer.Dispose();
            Panel.Stop();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) Finish();
            base.Dispose(disposing);
            if (disposing) Picture.Dispose();
        }

        protected override bool ShowWithoutActivation { get { return true; } }
        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams p = base.CreateParams;
                p.ExStyle |= Win.NotOnTaskbar | Win.Layered;
                return p;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            Win.SetLayeredWindowAttributes(Handle, 0, 255, ByAlpha); // it isn't drawn until this is set
            Round(true);
        }

        protected override void WndProc(ref Message m)
        {
            const int Activate = 0x6, SettingChange = 0x1A, DisplayChange = 0x7E;
            base.WndProc(ref m);
            if (m.Msg == Activate && ((long)m.WParam & 0xFFFF) != 0 && Page != null) Page.TypeHere();
            if ((m.Msg == DisplayChange || m.Msg == SettingChange) && IsHandleCreated && !finished) BeginInvoke((Action)Settle);
        }

        // ---- Place and size

        // The usable part of the screen it's on.
        private Rectangle Room
        {
            get
            {
                Rectangle[] all = Screens();
                return all.Length == 0 ? new Rectangle(Location, Size) : Placement.ScreenFor(Bounds, all);
            }
        }

        // Puts the panel where it belongs. If that screen is gone it's put on another one, but where it belongs is still
        // remembered, so it goes back when the screen does.
        public void Settle()
        {
            if (finished) return;
            Rectangle[] all = Screens();
            Point at = Placement.Keep(new Rectangle(spot.At ?? Placement.Start(Size, all), Size), all).Location;
            if (at != Location) PutAt(at);
        }

        private void MovedTo(Point at, bool done)
        {
            PutAt(at);
            if (!done) return;
            spot.At = Placement.Keep(Bounds, Screens()).Location;
            Remember();
            Settle();
        }

        private void PutAt(Point at)
        {
            if (!IsHandleCreated) { Location = at; return; }
            const uint Only = Win.KeepSize | Win.KeepOrder | Win.NoActivate | Win.OwnerToo;
            IntPtr both = Win.BeginDeferWindowPos(2);
            both = Win.DeferWindowPos(both, Handle, IntPtr.Zero, at.X, at.Y, 0, 0, Only);
            both = Win.DeferWindowPos(both, Picture.Handle, IntPtr.Zero, at.X, at.Y, 0, 0, Only);
            Win.EndDeferWindowPos(both);
        }

        private void SizedTo(Size size, bool done)
        {
            if (size != Size) Size = size;
            if (!done) return;
            int now = ColorTranslator.ToWin32(Panel.EdgeColor);
            if (now != edge) Win.DwmSetWindowAttribute(Handle, BorderColor, ref now, 4);
            edge = now;
            Settle();
        }

        // Windows 11 rounds the corners. Older ones leave them square.
        private void Round(bool on)
        {
            int how = on ? 2 : 1;
            Win.DwmSetWindowAttribute(Handle, Corners, ref how, 4);
        }
        private const int Corners = 33, BorderColor = 34;
        private const uint ByAlpha = 2;
        private const byte Barely = 1; // out of 255. At 0 it would get no mouse

        // ---- Lock, on top, show and hide

        public bool Locked
        {
            get { return spot.Locked; }
            set
            {
                spot.Locked = value;
                Panel.Lock(value);
                Remember();
            }
        }

        public bool OnTop
        {
            get { return spot.OnTop; }
            set
            {
                spot.OnTop = value;
                raised = false;
                SetOnTop(value);
                Remember();
            }
        }

        private void Remember()
        {
            if (!spot.Save(Panel.DataFolder)) Panel.Warn("The panel's place couldn't be saved");
        }

        private void SetOnTop(bool on)
        {
            IntPtr after = on ? Win.OnTop : Win.NotOnTop;
            const uint Only = Win.KeepSize | Win.KeepPlace | Win.NoActivate | Win.OwnerToo;
            Win.SetWindowPos(Picture.Handle, after, 0, 0, 0, 0, Only);
            Win.SetWindowPos(Handle, after, 0, 0, 0, 0, Only);
            if (covered) Behind();
        }

        // In front of other windows, without taking the keyboard.
        public void ShowPanel()
        {
            if (!Visible)
            {
                Settle();
                Show();
                if (covered) Behind();
            }
            SetOnTop(true);
            if (!spot.OnTop) SetOnTop(false);
        }

        // It goes on recording.
        public void HidePanel()
        {
            Panel.StopPreview();
            Win.SetWindowPos(Picture.Handle, IntPtr.Zero, 0, 0, 0, 0, Win.KeepSize | Win.KeepPlace | Win.KeepOrder | Win.NoActivate | Win.OwnerToo | HideIt);
            Hide();
        }
        private const uint HideIt = 0x80;

        // ---- Settings
        public void OpenSettings()
        {
            if (SettingsNow != null)
            {
                SettingsNow.Activate();
                return;
            }
            SettingsNow = new SettingsWindow(Panel, pageFolder, SmallIcon);
            SettingsNow.Location = Placement.Beside(Bounds, SettingsNow.Size, Room);
            SettingsNow.FormClosed += delegate { SettingsNow = null; };
            SettingsNow.Show(this);
        }

        // ---- See-through

        private bool ShowPicture(byte[] pixels, Size size)
        {
            if (size != Size || !Picture.Put(pixels, size)) return false;
            if (Visible) Behind();
            return true;
        }

        // Puts the picture right behind the page, and shows it.
        private void Behind()
        {
            Win.SetWindowPos(Picture.Handle, Handle, Left, Top, 0, 0, Win.KeepSize | Win.NoActivate | Win.OwnerToo | Win.ShowIt);
        }

        private void Cover(bool on)
        {
            if (on == covered || !IsHandleCreated) return;
            covered = on;
            if (on) Round(false); // or its edge and shadow would still be there
            Win.SetLayeredWindowAttributes(Handle, 0, on ? Barely : (byte)255, ByAlpha);
            if (on) return;
            Round(true);
            Win.SetWindowPos(Picture.Handle, IntPtr.Zero, 0, 0, 0, 0, Win.KeepSize | Win.KeepPlace | Win.KeepOrder | Win.NoActivate | Win.OwnerToo | HideIt);
        }

        // ---- Show desktop

        private void NewFront(IntPtr w)
        {
            if (finished) return;
            desktopLooks = 0;
            if (Desktop.Is(Win.KindOf(w)))
            {
                desktopLooks = 5; // the desktop may only come forward a moment later
                desktopTimer.Start();
                LookAtDesktop();
                return;
            }
            desktopTimer.Stop();
            uint process;
            Native.GetWindowThreadProcessId(w, out process);
            if (!raised || process == Native.GetCurrentProcessId()) return;
            raised = false;
            if (spot.OnTop) return;
            SetOnTop(false);
            Win.SetWindowPos(Handle, w, 0, 0, 0, 0, Win.KeepSize | Win.KeepPlace | Win.NoActivate | Win.OwnerToo); // behind what's used now
            if (covered) Behind();
        }

        private void LookAtDesktop()
        {
            if (desktopLooks-- <= 0) { desktopTimer.Stop(); return; }
            IntPtr front = Native.GetForegroundWindow();
            if (raised || !Visible || !Desktop.Is(Win.KindOf(front)) || !Desktop.Covers(front, Handle, w => Win.GetWindow(w, 3))) return;
            raised = true;
            SetOnTop(true);
        }
    }
}
