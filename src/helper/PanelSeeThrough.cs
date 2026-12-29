// When the panel is see-through, and the picture it shows then. The picture has the words of the clips on screen in it, so it
// only ever goes from here to the window that shows it, and never to the disk. Password-like clips are dots on the page, so
// also here.
using System;
using System.Drawing;
using System.Runtime.InteropServices;

namespace ClipboardPanel
{
    public partial class Panel
    {
        private const int LeaveMs = 250; // LeaveMs: so the panel doesn't flicker when the mouse only grazes its edge

        [ComVisible(false)] public Func<bool> MouseOver; // tests replace it
        [ComVisible(false)] public readonly SeeThrough Shots = new SeeThrough();

        private DateTime lastOver;
        private string mixedFrom;     // what the last picture was made from
        private byte[] under;         // the background, and what it was drawn from
        private string underKey;

        // "50 0": how see-through the panel should be now, and whether the mouse is over it. Busy: the page is being typed in or
        // has its filter box open.
        public string Fade(bool busy)
        {
            try
            {
                if (!running) return "0 0";
                bool over = MouseOver == null ? IsOver() : MouseOver();
                if (over) lastOver = Now;
                Style s = Shown;
                bool solid = busy || sizer != null || s.SolidOnHover && (over || menuOpen || dragging || Now - lastOver < TimeSpan.FromMilliseconds(LeaveMs));
                return (solid ? 0 : s.Clear) + " " + (over ? 1 : 0);
            }
            catch (Exception) { return "0 0"; }
        }

        // Draws the page's content, which it has put on black or white. False if that can't be done.
        public bool Shot(object element, bool white)
        {
            try
            {
                Shots.Draw(element, white, SizeNow());
                return true;
            }
            catch (Exception) { return false; }
        }

        // Makes the picture from the last two drawings and shows it behind the page, unless the one that's showing is still right.
        // The four numbers say where the scroll bar is.
        public string SeeThrough(bool showing, int left, int top, int width, int height)
        {
            return Try(delegate
            {
                Size size = SizeNow();
                if (Shots.OnBlack == null || Shots.OnWhite == null || Shots.Size != size || ShowPicture == null) throw new PanelException("The panel can't be drawn");
                string back = Json(LookOf(Shown)) + walls.Mark(Shown.Wallpaper) + size, from = back + Shots.Changes;
                if (showing && from == mixedFrom) return Done;
                if (back != underKey)
                {
                    using (Bitmap b = Drawing.Draw(Shown, size, true)) under = ClipboardPanel.SeeThrough.Bytes(b);
                    underKey = back;
                }
                byte[] mixed = ClipboardPanel.SeeThrough.Mix(Shots.OnBlack, Shots.OnWhite, under, size, Shown.Clear, new Rectangle(left, top, width, height), ColorsOf(Shown).All["#1d252d"]);
                if (!ShowPicture(mixed, size)) throw new PanelException("The panel can't be drawn");
                mixedFrom = from;
                return Done;
            });
        }

        // With its picture showing, the page's own window can't be seen, but it still gets the mouse.
        public void Cover(bool on)
        {
            try { if (HidePage != null) HidePage(on && running); }
            catch (Exception) { }
        }

        private Size SizeNow() { return Sizer.Fit(new Size(settings.Width, settings.Height), ScreenRoom()); }

        // False when another window covers it there.
        private bool IsOver()
        {
            Point p = Pointer();
            Edges page;
            if (window == IntPtr.Zero || !GetWindowRect(window, out page) || p.X < page.Left || p.Y < page.Top || p.X >= page.Right || p.Y >= page.Bottom) return false;
            return GetAncestor(WindowFromPoint(p), 2) == window;
        }

        private struct Edges { public int Left, Top, Right, Bottom; }
        [DllImport("user32.dll")] private static extern IntPtr WindowFromPoint(Point p);
        [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr window, out Edges edges);
    }
}
