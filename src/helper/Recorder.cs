// Hears copies, turns them into clips, and puts clips back on the clipboard.
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;
using ComTypes = System.Runtime.InteropServices.ComTypes;

namespace ClipboardPanel
{
    public enum Skip { None, Private, Own, Empty, TooLarge }

    public class ClipboardBusyException : Exception
    {
        public ClipboardBusyException() : base("Another program was using the clipboard") { }
    }

    // One copy on its way to becoming a clip. Read fills in the contents, Finish fills in Clip and Thumb.
    public class Capture
    {
        public Skip Skip;
        public string Source = "";
        public DateTime At = DateTime.UtcNow;
        public Payload Payload;
        public Clip Clip;
        public byte[] Thumb;
        public int Number; // which change of the clipboard it came from, or 0 for something dropped in
        internal Bitmap Image;
        internal byte[] Png;
    }

    public class Recorder
    {
        public const string OwnFormat = "ClipboardPanel.Id";
        private const string HtmlFormat = "HTML Format";
        private const string RtfFormat = "Rich Text Format";
        private const string PngFormat = "PNG";
        private const int Tries = 5;
        private const int RetryMs = 60;
        private const int ThumbWidth = 440;
        private const int ThumbHeight = 192;

        // The only places that touch the real clipboard. Tests replace them.
        public Func<Action, Action<IntPtr>, IDisposable> Listen = (changed, front) => new Watcher(changed, front);
        public Func<string> CopiedFrom = delegate { return Native.ProgramOf(Native.GetClipboardOwner()); };
        public Func<IDataObject> ReadClipboard = ReadRealClipboard;
        public Action<DataObject> WriteClipboard = d => Clipboard.SetDataObject(d, true, Tries, RetryMs);

        private Action<Capture> heard;
        private Action busy;
        private IDisposable watcher;
        private Timer reader;
        private IntPtr lastWindow; // of the last program in use outside the sidebar
        private string source = "";
        private int triesLeft;

        public void Start(Action<Capture> onHeard, Action onBusy)
        {
            heard = onHeard;
            busy = onBusy;
            reader = new Timer { Interval = RetryMs };
            reader.Tick += delegate { ReadNow(); };
            watcher = Listen(Changed, delegate(IntPtr w) { lastWindow = w; });
        }

        public void Stop()
        {
            if (watcher != null) watcher.Dispose();
            watcher = null;
            if (reader != null) reader.Dispose();
            reader = null;
            lastWindow = IntPtr.Zero;
        }

        // One copy often sends several notices close together, so wait briefly and read once.
        public void Changed()
        {
            if (reader == null) return;
            source = CopiedFrom();
            triesLeft = Tries;
            reader.Stop();
            reader.Start();
        }

        public IntPtr LastWindow { get { return lastWindow; } }

        public void ReturnFocus()
        {
            if (lastWindow != IntPtr.Zero && Native.IsWindow(lastWindow)) Native.SetForegroundWindow(lastWindow);
        }

        private void ReadNow()
        {
            try
            {
                triesLeft--;
                Capture c;
                try { c = Read(ReadClipboard(), source, triesLeft <= 0); }
                catch (Exception)
                {
                    if (triesLeft > 0) return; // the timer tries again
                    if (reader != null) reader.Stop();
                    busy();
                    return;
                }
                if (reader != null) reader.Stop();
                heard(c);
            }
            catch (Exception) { } // nothing may reach the sidebar
        }

        // Windows' own wait for a locked clipboard can take a second, so check first and let the timer wait.
        private static IDataObject ReadRealClipboard()
        {
            if (!Native.OpenClipboard(IntPtr.Zero)) throw new ClipboardBusyException();
            Native.CloseClipboard();
            return Clipboard.GetDataObject();
        }

        // Takes what's needed off the clipboard, quickly. Slow work is left to Finish.
        public static Capture Read(IDataObject data, string source, bool lastTry)
        {
            Capture c = new Capture { Source = source };
            if (data == null) return SkipIt(c, Skip.Empty);
            if (data.GetDataPresent(OwnFormat, false)) return SkipIt(c, Skip.Own);
            if (Rules.IsPrivate(data)) return SkipIt(c, Skip.Private);

            string text = Get(data, DataFormats.UnicodeText) as string;
            bool picture = data.GetDataPresent(DataFormats.Bitmap, false);
            if (!string.IsNullOrEmpty(text) && !(picture && text.Trim() == ""))
            {
                if (text.Length * 2L > Limits.ClipBytes) return SkipIt(c, Skip.TooLarge);
                c.Payload = new Payload();
                c.Payload.Formats["text"] = Encoding.Unicode.GetBytes(text);
                AddRaw(c.Payload, "html", data, HtmlFormat, lastTry);
                AddRaw(c.Payload, "rtf", data, RtfFormat, lastTry);
                if (c.Payload.Size > Limits.ClipBytes) return SkipIt(c, Skip.TooLarge);
                return c;
            }
            if (picture)
            {
                // Some programs also offer a PNG, which keeps see-through parts.
                byte[] png = Raw(data, PngFormat);
                if (png != null && png.Length > 8 && BitConverter.ToUInt64(png, 0) == 0x0A1A0A0D474E5089) c.Png = png;
                else c.Image = (Bitmap)Get(data, DataFormats.Bitmap); // Finish disposes it
                return c;
            }
            string[] files = Get(data, DataFormats.FileDrop) as string[];
            if (files != null && files.Length > 0)
            {
                c.Payload = new Payload();
                c.Payload.Formats["files"] = Encoding.Unicode.GetBytes(string.Join("\n", files));
                return c;
            }
            return SkipIt(c, Skip.Empty);
        }

        private static Capture SkipIt(Capture c, Skip why)
        {
            c.Skip = why;
            c.Payload = null;
            return c;
        }

        // Offered but not readable means another program has the clipboard at this moment.
        private static object Get(IDataObject data, string format)
        {
            if (!data.GetDataPresent(format, false)) return null;
            object value = data.GetData(format, false);
            if (value == null) throw new ClipboardBusyException();
            return value;
        }

        private static void AddRaw(Payload p, string name, IDataObject data, string format, bool lastTry)
        {
            if (!data.GetDataPresent(format, false)) return;
            byte[] b = Raw(data, format);
            if (b == null && !lastTry) throw new ClipboardBusyException();
            if (b == null) return; // keep the plain text rather than nothing
            int end = Array.IndexOf(b, (byte)0);
            if (end >= 0) Array.Resize(ref b, end);
            p.Formats[name] = b;
        }

        // The bytes exactly as the other program supplied them.
        private static byte[] Raw(IDataObject data, string format)
        {
            ComTypes.IDataObject com = data as ComTypes.IDataObject;
            if (com == null || !data.GetDataPresent(format, false)) return null;
            ComTypes.FORMATETC want = new ComTypes.FORMATETC
            {
                cfFormat = unchecked((short)DataFormats.GetFormat(format).Id),
                dwAspect = ComTypes.DVASPECT.DVASPECT_CONTENT,
                lindex = -1,
                tymed = ComTypes.TYMED.TYMED_HGLOBAL
            };
            ComTypes.STGMEDIUM got;
            try { com.GetData(ref want, out got); }
            catch (Exception) { return null; }
            try
            {
                IntPtr p = Native.GlobalLock(got.unionmember);
                if (p == IntPtr.Zero) return null;
                try
                {
                    byte[] b = new byte[(long)Native.GlobalSize(got.unionmember)];
                    Marshal.Copy(p, b, 0, b.Length);
                    return b;
                }
                finally { Native.GlobalUnlock(got.unionmember); }
            }
            finally { Native.ReleaseStgMedium(ref got); }
        }

        // The slow part: packing pictures, thumbnails, titles. Runs on the background thread.
        public static void Finish(Capture c)
        {
            Clip k = new Clip { Id = Clip.NewId(), Source = c.Source, LastCopied = c.At };
            byte[] b;
            if (c.Payload == null) FinishImage(c, k);
            else if (c.Payload.Formats.TryGetValue("text", out b)) FinishText(c, k, b);
            else FinishFiles(c, k, c.Payload.Formats["files"]);
            if (c.Payload == null) { SkipIt(c, Skip.Empty); return; }
            if (c.Payload.Size > Limits.ClipBytes) { SkipIt(c, Skip.TooLarge); return; }
            k.Bytes = c.Payload.Size;
            if (k.Look == Look.Image) k.ImageBytes = k.Bytes;
            k.Tab = Rules.TabOf(k.Look);
            k.HasThumb = c.Thumb != null;
            c.Clip = k;
        }

        private static void FinishText(Capture c, Clip k, byte[] bytes)
        {
            string text = Encoding.Unicode.GetString(bytes);
            k.Look = Rules.IsLink(text) ? Look.Link : Look.Text;
            k.Title = TitleOf(text);
            k.Icon = Rules.IconFor(k.Look, text, null);
            byte[] rtf, html;
            c.Payload.Formats.TryGetValue("rtf", out rtf);
            c.Payload.Formats.TryGetValue("html", out html);
            FontLook look = ClipFont.Read(rtf, html);
            k.Font = look.Name;
            k.Bold = look.Bold;
            k.Italic = look.Italic;
            k.Hash = HashOf("text", bytes);
            if (Rules.LooksSecret(text)) k.SecretUntil = c.At.AddSeconds(Limits.SecretSeconds);
        }

        private static string TitleOf(string text)
        {
            string s = text.TrimStart();
            s = Regex.Replace(s.Substring(0, Math.Min(s.Length, 4 * Limits.TitleLength)), @"[\s\p{Cc}]+", " ").Trim();
            if (s == "") return "(blank text)";
            if (s.Length <= Limits.TitleLength) return s;
            int cut = char.IsHighSurrogate(s[Limits.TitleLength - 1]) ? Limits.TitleLength - 1 : Limits.TitleLength;
            return s.Substring(0, cut);
        }

        private static void FinishImage(Capture c, Clip k)
        {
            using (Bitmap image = c.Image ?? Decode(c.Png))
            {
                c.Image = null;
                if (image == null) return;
                byte[] png = PngOf(image);
                k.Look = Look.Image;
                k.Icon = Rules.IconFor(k.Look, null, null);
                k.Title = "Picture";
                k.Detail = image.Width + " x " + image.Height;
                k.Hash = HashOf("image", png);
                c.Payload = new Payload();
                c.Payload.Formats["png"] = png;
                c.Thumb = ThumbOf(image);
            }
        }

        private static void FinishFiles(Capture c, Clip k, byte[] bytes)
        {
            string joined = Encoding.Unicode.GetString(bytes);
            string[] paths = joined.Split('\n');
            k.Look = Rules.LookOfFiles(paths);
            k.Icon = Rules.IconFor(k.Look, null, paths);
            k.Several = paths.Length > 1;
            k.Hash = HashOf("files", Encoding.Unicode.GetBytes(joined.ToUpperInvariant()));
            string parent = Path.GetDirectoryName(paths[0]) ?? "";
            k.Detail = NameOf(parent);
            if (paths.Length > 1)
            {
                k.Title = paths.Length + " " + Plural(k.Look);
                return;
            }
            k.Title = NameOf(paths[0]);
            if (k.Look == Look.Folder || k.Look == Look.Audio || k.Look == Look.Video) k.Detail = k.Look.ToString();
            if (k.Look != Look.Picture) return;
            k.Detail = "";
            using (Bitmap image = DecodeFile(paths[0]))
            {
                if (image != null) c.Thumb = ThumbOf(image);
            }
        }

        private static string NameOf(string path)
        {
            string name = Path.GetFileName(path);
            return name == "" ? path : name;
        }

        private static string Plural(Look look)
        {
            switch (look)
            {
                case Look.Picture: return "pictures";
                case Look.Audio: return "audio files";
                case Look.Video: return "videos";
                case Look.Folder: return "folders";
                case Look.File: return "files";
                default: return "items";
            }
        }

        private static string HashOf(string kind, byte[] bytes)
        {
            using (SHA256 sha = SHA256.Create()) return kind + ":" + Convert.ToBase64String(sha.ComputeHash(bytes));
        }

        private static byte[] PngOf(Image image)
        {
            using (MemoryStream s = new MemoryStream())
            {
                image.Save(s, ImageFormat.Png);
                return s.ToArray();
            }
        }

        // Null when it isn't a picture Windows can read.
        internal static Bitmap Decode(byte[] bytes)
        {
            if (bytes == null) return null;
            try
            {
                using (MemoryStream s = new MemoryStream(bytes))
                using (Image image = Image.FromStream(s, false, false))
                {
                    Turn(image);
                    return new Bitmap(image);
                }
            }
            catch (Exception) { return null; }
        }

        internal static Bitmap DecodeFile(string path)
        {
            try
            {
                // Files kept only in the cloud would be downloaded by reading them, so they're left alone.
                const int online = 0x1000 | 0x40000 | 0x400000;
                FileInfo f = new FileInfo(path);
                if (((int)f.Attributes & online) != 0 || f.Length > Limits.ClipBytes) return null;
                return Decode(File.ReadAllBytes(path));
            }
            catch (Exception) { return null; }
        }

        // Phone photos are often stored sideways with a note saying which way is up.
        private static void Turn(Image image)
        {
            const int orientation = 0x112;
            if (!image.PropertyIdList.Contains(orientation)) return;
            switch (image.GetPropertyItem(orientation).Value[0])
            {
                case 3: image.RotateFlip(RotateFlipType.Rotate180FlipNone); break;
                case 6: image.RotateFlip(RotateFlipType.Rotate90FlipNone); break;
                case 8: image.RotateFlip(RotateFlipType.Rotate270FlipNone); break;
            }
        }

        private static byte[] ThumbOf(Image image)
        {
            double scale = Math.Min(1, Math.Min((double)ThumbWidth / image.Width, (double)ThumbHeight / image.Height));
            int w = Math.Max(1, (int)Math.Round(image.Width * scale)), h = Math.Max(1, (int)Math.Round(image.Height * scale));
            using (Bitmap small = new Bitmap(w, h))
            {
                using (Graphics g = Graphics.FromImage(small))
                {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                    g.DrawImage(image, 0, 0, w, h);
                }
                return PngOf(small);
            }
        }

        // What goes back on the clipboard. The panel's own mark stops it being recorded as a new copy.
        public static DataObject Build(Payload p, string id, bool secret)
        {
            DataObject d = new DataObject();
            byte[] b;
            if (p.Formats.TryGetValue("text", out b)) d.SetData(DataFormats.UnicodeText, false, Encoding.Unicode.GetString(b));
            if (p.Formats.TryGetValue("html", out b)) d.SetData(HtmlFormat, false, Ended(b));
            if (p.Formats.TryGetValue("rtf", out b)) d.SetData(RtfFormat, false, Ended(b));
            if (p.Formats.TryGetValue("files", out b)) d.SetData(DataFormats.FileDrop, false, Encoding.Unicode.GetString(b).Split('\n'));
            if (p.Formats.TryGetValue("png", out b))
            {
                d.SetData(PngFormat, false, new MemoryStream(b));
                using (Bitmap image = Decode(b))
                {
                    if (image == null) throw new InvalidDataException("This clip can't be read.");
                    Bitmap flat = new Bitmap(image.Width, image.Height, PixelFormat.Format24bppRgb);
                    using (Graphics g = Graphics.FromImage(flat))
                    {
                        g.Clear(Color.White);
                        g.DrawImage(image, 0, 0, image.Width, image.Height);
                    }
                    d.SetData(DataFormats.Bitmap, false, flat);
                }
            }
            Mark(d, id, secret);
            return d;
        }

        // Only the words, or the full locations of files.
        public static DataObject BuildPlain(Payload p, string id, bool secret)
        {
            byte[] b;
            string text = p.Formats.TryGetValue("text", out b) ? Encoding.Unicode.GetString(b) : string.Join("\r\n", Opener.PathsOf(p));
            if (text == "") throw new PanelException("A picture has no plain text");
            DataObject d = new DataObject();
            d.SetData(DataFormats.UnicodeText, false, text);
            Mark(d, id, secret);
            return d;
        }

        private static void Mark(DataObject d, string id, bool secret)
        {
            d.SetData(OwnFormat, false, new MemoryStream(Encoding.ASCII.GetBytes(id)));
            if (secret)
            {
                d.SetData("ExcludeClipboardContentFromMonitorProcessing", false, new MemoryStream(BitConverter.GetBytes(1)));
                d.SetData("CanIncludeInClipboardHistory", false, new MemoryStream(BitConverter.GetBytes(0)));
                d.SetData("CanUploadToCloudClipboard", false, new MemoryStream(BitConverter.GetBytes(0)));
            }
        }

        private static MemoryStream Ended(byte[] b)
        {
            Array.Resize(ref b, b.Length + 1); // these formats end with a zero
            return new MemoryStream(b);
        }
    }

    // Tells the recorder when something is copied, and which program outside the sidebar is in front.
    internal class Watcher : NativeWindow, IDisposable
    {
        private const int WmClipboardUpdate = 0x031D;
        private readonly Action changed;
        private readonly Action<IntPtr> front;
        private readonly Native.WinEventProc onForeground; // kept so it isn't collected while Windows uses it
        private IntPtr hook;

        public Watcher(Action changed, Action<IntPtr> front)
        {
            this.changed = changed;
            this.front = front;
            CreateHandle(new CreateParams { Parent = new IntPtr(-3) }); // HWND_MESSAGE
            if (!Native.AddClipboardFormatListener(Handle))
            {
                int error = Marshal.GetLastWin32Error();
                DestroyHandle();
                throw new Win32Exception(error);
            }
            Remember(Native.GetForegroundWindow());
            onForeground = delegate(IntPtr h, uint e, IntPtr w, int o, int c, uint t, uint ms) { Remember(w); };
            hook = Native.SetWinEventHook(3, 3, IntPtr.Zero, onForeground, 0, 0, 0); // EVENT_SYSTEM_FOREGROUND
        }

        public void Dispose()
        {
            if (hook != IntPtr.Zero) Native.UnhookWinEvent(hook);
            hook = IntPtr.Zero;
            Native.RemoveClipboardFormatListener(Handle);
            DestroyHandle();
        }

        private void Remember(IntPtr w)
        {
            uint process;
            Native.GetWindowThreadProcessId(w, out process);
            if (process != 0 && process != Native.GetCurrentProcessId()) front(w);
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == WmClipboardUpdate)
            {
                try { changed(); }
                catch (Exception) { }
                return;
            }
            base.WndProc(ref m);
        }
    }

    internal static class Native
    {
        public delegate void WinEventProc(IntPtr hook, uint evt, IntPtr window, int obj, int child, uint thread, uint time);

        [DllImport("user32.dll", SetLastError = true)] public static extern bool AddClipboardFormatListener(IntPtr window);
        [DllImport("user32.dll")] public static extern bool RemoveClipboardFormatListener(IntPtr window);
        [DllImport("user32.dll")] public static extern bool OpenClipboard(IntPtr window);
        [DllImport("user32.dll")] public static extern bool CloseClipboard();
        [DllImport("user32.dll")] public static extern IntPtr GetClipboardOwner();
        [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr window);
        [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr window);
        [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
        [DllImport("user32.dll")] public static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr module, WinEventProc proc, uint process, uint thread, uint flags);
        [DllImport("user32.dll")] public static extern bool UnhookWinEvent(IntPtr hook);
        [DllImport("kernel32.dll")] public static extern uint GetCurrentProcessId();
        [DllImport("kernel32.dll")] public static extern IntPtr GlobalLock(IntPtr memory);
        [DllImport("kernel32.dll")] public static extern bool GlobalUnlock(IntPtr memory);
        [DllImport("kernel32.dll")] public static extern UIntPtr GlobalSize(IntPtr memory);
        [DllImport("ole32.dll")] public static extern void ReleaseStgMedium(ref ComTypes.STGMEDIUM medium);

        // The program's name without .exe, or "" when Windows can't say.
        public static string ProgramOf(IntPtr w)
        {
            try
            {
                uint process;
                GetWindowThreadProcessId(w, out process);
                if (process == 0) return "";
                using (Process p = Process.GetProcessById((int)process)) return p.ProcessName;
            }
            catch (Exception) { return ""; }
        }
    }
}
