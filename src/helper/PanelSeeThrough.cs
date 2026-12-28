// When the panel is see-through, and the picture it shows then.
//
// The sidebar can only load that picture from a file, and it shows the words of the clips on screen. So the file is marked
// temporary, which keeps Windows from writing it to the disk if it can, and it's deleted a second later, once the sidebar has
// loaded it. Password-like clips are dots on the page, so also here.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;

namespace ClipboardPanel
{
    public partial class Panel
    {
        private const string SeeThroughName = "look/see-";
        private const int LoadMs = 1000, LeaveMs = 250; // LeaveMs: so the panel doesn't flicker when the mouse only grazes its edge

        [ComVisible(false)] public Func<bool> MouseOver; // tests replace it
        [ComVisible(false)] public readonly SeeThrough Shots = new SeeThrough();

        private readonly List<KeyValuePair<string, DateTime>> passing = new List<KeyValuePair<string, DateTime>>(); // files, and when they were made
        private DateTime lastOver;
        private string mixedFrom;     // what the last picture was made from
        private int seeNumber;
        private byte[] under;         // the background, and what it was drawn from
        private string underKey;

        // "50 0": how see-through the panel should be now, and whether the mouse is over it. Busy: the page is being typed in or
        // has its filter box open. The page asks many times a second, so this also clears away the files.
        public string Fade(bool busy)
        {
            try
            {
                if (!running) return "0 0";
                RemovePassing(false);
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

        // Makes the picture from the last two drawings, and gives its address, or "" when the one that's showing is still right.
        // The four numbers say where the scroll bar is.
        public string SeeThrough(bool showing, int left, int top, int width, int height)
        {
            return Try(delegate
            {
                Size size = SizeNow();
                if (Shots.OnBlack == null || Shots.OnWhite == null || Shots.Size != size || string.IsNullOrEmpty(GadgetFolder)) throw new PanelException("The panel can't be drawn");
                string back = Json(LookOf(Shown)) + walls.Mark(Shown.Wallpaper) + size, from = back + Shots.Changes;
                if (showing && from == mixedFrom) return Json(Map("picture", ""));
                if (back != underKey)
                {
                    using (Bitmap b = Drawing.Draw(Shown, size)) under = ClipboardPanel.SeeThrough.Bytes(b);
                    underKey = back;
                }
                byte[] mixed = ClipboardPanel.SeeThrough.Mix(Shots.OnBlack, Shots.OnWhite, under, size, Shown.Clear, new Rectangle(left, top, width, height), ColorsOf(Shown).All["#1d252d"]);
                string name = SeeThroughName + ++seeNumber + ".png", path = Path.Combine(GadgetFolder, name.Replace('/', '\\')); // a new name each time, or the old one would stay
                Directory.CreateDirectory(Path.GetDirectoryName(path));
                using (Bitmap b = ClipboardPanel.SeeThrough.Picture(mixed, size))
                using (MemoryStream m = new MemoryStream())
                {
                    b.Save(m, ImageFormat.Png);
                    passing.Add(new KeyValuePair<string, DateTime>(path, Now));
                    using (FileStream f = File.Create(path))
                    {
                        File.SetAttributes(path, FileAttributes.Temporary | FileAttributes.NotContentIndexed);
                        m.WriteTo(f);
                    }
                }
                mixedFrom = from;
                return Json(Map("picture", name));
            });
        }

        // With the box unticked, the panel is used while it's see-through, so the page's window has to get the mouse everywhere.
        // It does once it has no see-through color and is itself nearly invisible instead. The page has nothing to show then.
        // The page calls this again and again while it's faded, because the sidebar sets its window up anew for its own Opacity.
        public void CatchMouse(bool faded)
        {
            try
            {
                uint key, flags;
                byte alpha;
                if (window == IntPtr.Zero || !GetLayeredWindowAttributes(window, out key, out alpha, out flags)) return;
                bool now = flags == ByAlpha && alpha == Barely;
                if (faded && running && !Shown.SolidOnHover)
                {
                    if (now || (flags & ByColor) == 0) return;
                    sidebarHad = new LayerLook { Key = key, Alpha = alpha, Flags = flags };
                    SetLayeredWindowAttributes(window, 0, Barely, ByAlpha);
                }
                else if (sidebarHad != null)
                {
                    if (now) SetLayeredWindowAttributes(window, sidebarHad.Key, sidebarHad.Alpha, sidebarHad.Flags);
                    sidebarHad = null;
                }
            }
            catch (Exception) { }
        }
        private const byte Barely = 1; // out of 255. At 0 it would get no mouse.
        private const uint ByColor = 1, ByAlpha = 2;
        private LayerLook sidebarHad;     // how the sidebar had the page's window
        private class LayerLook { public uint Key, Flags; public byte Alpha; }

        private Size SizeNow() { return Sizer.Fit(new Size(settings.Width, settings.Height), ScreenRoom()); }

        // The sidebar gives a gadget two windows: one for the background, and one in front of it for the page. The page's window
        // gets the mouse only where the panel is quite solid. Everywhere else it's the background's, which is a little larger.
        private bool IsOver()
        {
            Point p = Pointer();
            Edges page;
            if (window == IntPtr.Zero || !GetWindowRect(window, out page) || p.X < page.Left || p.Y < page.Top || p.X >= page.Right || p.Y >= page.Bottom) return false;
            IntPtr under = GetAncestor(WindowFromPoint(p), 2);
            return under == window || under != IntPtr.Zero && under == GetWindow(window, 4); // 4: the window it belongs to
        }

        // One that can't be deleted yet is tried again the next time.
        private void RemovePassing(bool all)
        {
            for (int i = passing.Count - 1; i >= 0; i--)
            {
                if (!all && Now - passing[i].Value < TimeSpan.FromMilliseconds(LoadMs)) continue;
                try
                {
                    File.Delete(passing[i].Key);
                    passing.RemoveAt(i);
                }
                catch (Exception) { }
            }
        }

        // On closing. The sidebar may still have the last one open for a moment, so a thread of its own keeps trying for a while.
        private void RemoveLast()
        {
            RemovePassing(true);
            if (passing.Count == 0) return;
            List<string> left = passing.Select(p => p.Key).ToList();
            passing.Clear();
            new Thread(delegate()
            {
                for (int tries = LastMs / RetryMs; tries > 0 && left.Count > 0; tries--)
                {
                    Thread.Sleep(RetryMs);
                    left.RemoveAll(delegate(string path)
                    {
                        try { File.Delete(path); return true; }
                        catch (Exception) { return false; }
                    });
                }
            }) { IsBackground = true, Name = "Clipboard Panel last picture" }.Start();
        }
        private const int LastMs = 30000, RetryMs = 100;

        // Those left behind if the sidebar was cut off.
        private void RemoveLeftOver()
        {
            try
            {
                string folder = Path.Combine(GadgetFolder, "look");
                if (GadgetFolder == "" || !Directory.Exists(folder)) return;
                foreach (string old in Directory.GetFiles(folder, "see-*.png")) File.Delete(old);
            }
            catch (Exception) { }
        }

        private struct Edges { public int Left, Top, Right, Bottom; }
        [DllImport("user32.dll")] private static extern IntPtr WindowFromPoint(Point p);
        [DllImport("user32.dll")] private static extern IntPtr GetWindow(IntPtr window, uint which);
        [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr window, out Edges edges);
        [DllImport("user32.dll")] private static extern bool GetLayeredWindowAttributes(IntPtr window, out uint key, out byte alpha, out uint flags);
        [DllImport("user32.dll")] private static extern bool SetLayeredWindowAttributes(IntPtr window, uint key, byte alpha, uint flags);
    }
}
