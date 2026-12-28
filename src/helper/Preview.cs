// The window that shows more of a clip while the mouse rests on it. It never takes the keyboard, clicks pass through it,
// and it watches the pointer itself, because the page may not hear the mouse leave.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;
using Timer = System.Windows.Forms.Timer;

namespace ClipboardPanel
{
    public class PreviewContents
    {
        public string Text = "";
        public Bitmap Image;
        public string Font;
        public bool Bold, Italic;
    }

    public class Preview
    {
        private const int WaitMs = 500, LookMs = 50, Gap = 8, Pad = 10;
        private const int MostText = 2000, MostFiles = 20, MostWidth = 640, MostHeight = 480, MostTall = 700, LeastRoom = 120;
        private const int RowWidth = 200, ThumbHeight = 96; // what a row can already show
        private const TextFormatFlags Flow = TextFormatFlags.WordBreak | TextFormatFlags.TextBoxControl | TextFormatFlags.NoPrefix | TextFormatFlags.ExpandTabs;

        public Func<Palette> Colors = () => new Palette(new Style());

        // Tests replace these.
        public Func<Point> Pointer = () => Cursor.Position;
        public Func<bool> Pressed = Press.AnyButtonDown;
        public Func<Point, Rectangle> PanelAt = OwnWindowAt;
        public Func<Rectangle, Rectangle> ScreenAt = r => Screen.FromRectangle(r).WorkingArea;

        private readonly Func<string, PreviewContents> load; // null when there's nothing more to show
        private readonly object gate = new object();
        private Timer timer;
        private Stopwatch since;
        private PreviewWindow window;
        private string wanted;
        private Rectangle panel, screen;
        private Point at;
        private bool asked;
        private int turn;        // goes up whenever the mouse moves on, so a late answer is dropped
        private Bitmap answer;

        public Preview(Func<string, PreviewContents> load) { this.load = load; }

        public bool Showing { get { return window != null; } }
        public Rectangle Area { get { return window == null ? Rectangle.Empty : window.Bounds; } }
        public IntPtr Window { get { return window == null ? IntPtr.Zero : window.Handle; } }

        // The mouse is on this clip now, or on none if it's empty.
        public void Hover(string id)
        {
            if (id == wanted) return;
            Close();
            if (string.IsNullOrEmpty(id)) return;
            wanted = id;
            since = Stopwatch.StartNew();
            if (timer == null)
            {
                timer = new Timer { Interval = LookMs };
                timer.Tick += delegate { Watch(); };
            }
            timer.Start();
        }

        public void Close()
        {
            wanted = null;
            asked = false;
            if (timer != null) timer.Stop();
            lock (gate)
            {
                turn++;
                if (answer != null) answer.Dispose();
                answer = null;
            }
            if (window != null) window.Dispose();
            window = null;
        }

        public void Stop()
        {
            Close();
            if (timer != null) timer.Dispose();
            timer = null;
        }

        private void Watch()
        {
            try
            {
                Point p = Pointer();
                if (Pressed() || (asked && !panel.Contains(p))) { Close(); return; }
                if (window != null || since.ElapsedMilliseconds < WaitMs) return;
                if (!asked) { Ask(p); return; }
                Bitmap ready;
                lock (gate)
                {
                    ready = answer;
                    answer = null;
                }
                if (ready != null) window = new PreviewWindow(ready, Place(panel, at.Y, ready.Size, screen));
            }
            catch (Exception) { Close(); }
        }

        private void Ask(Point p)
        {
            at = p;
            panel = PanelAt(p);
            asked = true;
            if (!panel.Contains(p)) { Close(); return; }
            screen = ScreenAt(panel);
            Size most = new Size(Math.Max(screen.Right - panel.Right, panel.Left - screen.Left) - 2 * Gap, Math.Min(MostTall, screen.Height - 2 * Gap));
            if (most.Width < LeastRoom) return;
            string id = wanted;
            Palette colors = Colors(); // here, because it uses the wallpaper, which only this thread may touch
            int mine;
            lock (gate) mine = turn;
            new Thread(delegate()
            {
                Bitmap drawn = null;
                try
                {
                    PreviewContents c = load(id);
                    if (c != null) drawn = Draw(c, most, colors);
                }
                catch (Exception) { } // the clip went away or can't be read: no preview
                lock (gate)
                {
                    if (mine == turn) answer = drawn;
                    else if (drawn != null) drawn.Dispose();
                }
            }) { IsBackground = true, Name = "Clipboard Panel preview" }.Start();
        }

        // ---- What it shows

        public static PreviewContents Contents(Clip c, Payload p)
        {
            if (c.SecretUntil != null) return null;
            PreviewContents show = new PreviewContents { Font = c.Font, Bold = c.Bold, Italic = c.Italic };
            byte[] b;
            if (p.Formats.TryGetValue("text", out b))
            {
                string text = Encoding.Unicode.GetString(b).Trim();
                using (Font f = FontFor(show, 13, GraphicsUnit.Pixel))
                {
                    // A named clip shows its name in the list, so even short contents are worth showing.
                    if (c.Name == null && text.Length < 200 && text.IndexOfAny(new[] { '\r', '\n' }) < 0 && TextRenderer.MeasureText(text, f, Size.Empty, TextFormatFlags.NoPrefix).Width <= RowWidth) return null;
                }
                bool cut = text.Length > MostText;
                if (cut) text = text.Substring(0, char.IsHighSurrogate(text[MostText - 1]) ? MostText - 1 : MostText);
                show.Text = Regex.Replace(text.Replace("\r\n", "\n").Replace('\r', '\n'), @"[\p{Cc}-[\n\t]]", "") + (cut ? "\u2026" : "");
                return show;
            }
            string[] paths = Opener.PathsOf(p);
            show.Text = string.Join("\n", paths.Take(MostFiles)) + (paths.Length > MostFiles ? "\nand " + (paths.Length - MostFiles) + " more" : "");
            Bitmap full = p.Formats.TryGetValue("png", out b) ? Recorder.Decode(b) : c.Look == Look.Picture && paths.Length == 1 ? Recorder.DecodeFile(paths[0]) : null;
            if (full == null) return show.Text == "" ? null : show;
            using (full)
            {
                if (c.Name == null && show.Text == "" && full.Width <= RowWidth && full.Height <= ThumbHeight) return null;
                show.Image = Shrunk(full, MostWidth, MostHeight);
            }
            return show;
        }

        private static Bitmap Shrunk(Bitmap from, int width, int height)
        {
            double scale = Math.Min(1, Math.Min((double)width / from.Width, (double)height / from.Height));
            Bitmap small = new Bitmap(Math.Max(1, (int)Math.Round(from.Width * scale)), Math.Max(1, (int)Math.Round(from.Height * scale)), PixelFormat.Format24bppRgb);
            using (Graphics g = Graphics.FromImage(small))
            {
                g.Clear(Color.White);
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                g.DrawImage(from, 0, 0, small.Width, small.Height);
            }
            return small;
        }

        private static Font FontFor(PreviewContents c, float size, GraphicsUnit unit)
        {
            FontStyle style = (c.Bold ? FontStyle.Bold : 0) | (c.Italic ? FontStyle.Italic : 0);
            try { return new Font(c.Font ?? "Segoe UI", size, style, unit); }
            catch (ArgumentException) { return new Font("Segoe UI", size, style, unit); } // some fonts have no bold or italic
        }

        // A picture with its location under it, or words. Always drawn as plain text.
        private static Bitmap Draw(PreviewContents c, Size most, Palette colors)
        {
            Color back = colors.All["#26313b"];
            Bitmap image = c.Image;
            try
            {
                Size room = new Size(Math.Min(MostWidth, most.Width - 2 * Pad), most.Height - 2 * Pad), words = Size.Empty;
                using (Font f = FontFor(c, 10, GraphicsUnit.Point))
                {
                    if (c.Text != "")
                    {
                        words = TextRenderer.MeasureText(c.Text, f, new Size(room.Width, int.MaxValue), Flow);
                        words = new Size(Math.Min(words.Width, room.Width), Math.Min(words.Height, room.Height));
                    }
                    int gap = image != null && c.Text != "" ? Pad : 0;
                    if (image != null)
                    {
                        Bitmap fitted = Shrunk(image, room.Width, Math.Max(1, room.Height - words.Height - gap));
                        image.Dispose();
                        image = fitted;
                    }
                    int width = Math.Max(words.Width, image == null ? 0 : image.Width), top = Pad + (image == null ? 0 : image.Height + gap);
                    Bitmap all = new Bitmap(width + 2 * Pad, top + words.Height + Pad, PixelFormat.Format24bppRgb);
                    using (Graphics g = Graphics.FromImage(all))
                    using (Pen edge = new Pen(colors.All["#586675"]))
                    {
                        g.Clear(back);
                        g.DrawRectangle(edge, 0, 0, all.Width - 1, all.Height - 1);
                        if (image != null) g.DrawImage(image, Pad, Pad, image.Width, image.Height);
                        if (c.Text != "") TextRenderer.DrawText(g, c.Text, f, new Rectangle(Pad, top, width, words.Height), colors.Automatic, back, Flow);
                    }
                    return all;
                }
            }
            finally { if (image != null) image.Dispose(); }
        }

        // ---- Where it goes: beside the panel on the side with more room, level with the pointer, all on the screen

        public static Rectangle Place(Rectangle panel, int y, Size size, Rectangle screen)
        {
            bool right = screen.Right - panel.Right >= panel.Left - screen.Left;
            int top = Math.Max(screen.Top, Math.Min(y - 20, screen.Bottom - size.Height));
            return new Rectangle(new Point(right ? panel.Right + Gap : panel.Left - Gap - size.Width, top), size);
        }

        // The gadget's window, if that's what is under the pointer.
        private static Rectangle OwnWindowAt(Point p)
        {
            IntPtr w = GetAncestor(WindowFromPoint(p), 2); // GA_ROOT
            uint process;
            Edges r;
            Native.GetWindowThreadProcessId(w, out process);
            if (process != Native.GetCurrentProcessId() || !GetWindowRect(w, out r)) return Rectangle.Empty;
            return Rectangle.FromLTRB(r.Left, r.Top, r.Right, r.Bottom);
        }

        [StructLayout(LayoutKind.Sequential)] private struct Edges { public int Left, Top, Right, Bottom; }
        [DllImport("user32.dll")] private static extern IntPtr WindowFromPoint(Point p);
        [DllImport("user32.dll")] private static extern IntPtr GetAncestor(IntPtr window, uint which);
        [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr window, out Edges r);
    }

    internal class PreviewWindow : Form
    {
        // On top, not on the taskbar, clicks pass through (which needs a layered window), and never the active window.
        private const int OnTop = 0x8, PassThrough = 0x20, NotOnTaskbar = 0x80, Layered = 0x80000, NeverActive = 0x08000000;
        private readonly Bitmap picture;

        public PreviewWindow(Bitmap picture, Rectangle where)
        {
            this.picture = picture;
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            ShowInTaskbar = false;
            MinimumSize = Size.Empty;
            Opacity = 0.99; // a layered window isn't drawn until this is set
            Bounds = where;
            Show();
        }

        protected override bool ShowWithoutActivation { get { return true; } }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams p = base.CreateParams;
                p.ExStyle |= OnTop | PassThrough | NotOnTaskbar | Layered | NeverActive;
                return p;
            }
        }

        protected override void OnPaintBackground(PaintEventArgs e) { }
        protected override void OnPaint(PaintEventArgs e) { e.Graphics.DrawImageUnscaled(picture, 0, 0); }

        protected override void Dispose(bool disposing)
        {
            base.Dispose(disposing);
            if (disposing) picture.Dispose();
        }
    }
}
