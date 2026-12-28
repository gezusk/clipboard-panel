// While the panel is see-through, the sidebar shows one picture: what the page draws, over a faded background. The page
// itself is out of sight then, because its text can't have smooth edges on a see-through window.
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace ClipboardPanel
{
    // What the page draws, once on black and once on white. How much a pixel differs says how solid it is.
    public class SeeThrough
    {
        public byte[] OnBlack, OnWhite;
        public Size Size;
        public int Changes; // goes up when either one is different from the last time

        // This way of drawing works while the page's own script is running, so the black and white never reach the screen.
        public void Draw(object element, bool white, Size size)
        {
            using (Bitmap b = new Bitmap(size.Width, size.Height, PixelFormat.Format32bppRgb))
            {
                using (Graphics g = Graphics.FromImage(b))
                {
                    IntPtr to = g.GetHdc();
                    try { ((IElementRender)element).DrawToDC(to); }
                    finally { g.ReleaseHdc(to); }
                }
                Set(Bytes(b), white, size);
            }
        }

        public void Set(byte[] pixels, bool white, Size size)
        {
            if (size != Size || !Same(white ? OnWhite : OnBlack, pixels)) Changes++;
            if (size != Size) OnBlack = OnWhite = null;
            Size = size;
            if (white) OnWhite = pixels;
            else OnBlack = pixels;
        }

        private static bool Same(byte[] a, byte[] b)
        {
            if (a == null || a.Length != b.Length) return false;
            for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
            return true;
        }

        // Lays what was drawn over the background, which is made see-through by this many percent. The page's content starts one
        // pixel in from the edge. In the scroll bar, only its own color for "nothing here" fades.
        //
        // Nothing in it is fully solid (255). The sidebar shows such pixels in the page's window, and all others in the window
        // behind it. The page's window can't be seen while CatchMouse has it, so everything has to be in the one behind.
        private const byte Most = 254;
        public static byte[] Mix(byte[] black, byte[] white, byte[] under, Size size, int clear, Rectangle bar, Color track)
        {
            byte[] mixed = new byte[under.Length], faded = new byte[256];
            for (int n = 0; n < 256; n++) faded[n] = (byte)Math.Min(Most, Math.Round(n * (100 - clear) / 100.0));
            for (int y = 0; y < size.Height; y++)
            {
                for (int x = 0; x < size.Width; x++)
                {
                    bool edge = x == 0 || y == 0 || x == size.Width - 1 || y == size.Height - 1;
                    int i = (y * size.Width + x) * 4, f = i - (size.Width + 1) * 4, differ = 765;
                    if (!edge)
                    {
                        differ = Math.Max(0, white[f] - black[f]) + Math.Max(0, white[f + 1] - black[f + 1]) + Math.Max(0, white[f + 2] - black[f + 2]);
                        if (differ == 0 && black[f] == track.B && black[f + 1] == track.G && black[f + 2] == track.R && bar.Contains(x - 1, y - 1)) differ = 765;
                    }
                    // Nearly every pixel is one of these two: nothing drawn, or something solid.
                    if (differ == 765)
                    {
                        if (under[i + 3] == 0) continue;
                        mixed[i] = under[i];
                        mixed[i + 1] = under[i + 1];
                        mixed[i + 2] = under[i + 2];
                        mixed[i + 3] = faded[under[i + 3]];
                        continue;
                    }
                    if (differ == 0)
                    {
                        mixed[i] = black[f];
                        mixed[i + 1] = black[f + 1];
                        mixed[i + 2] = black[f + 2];
                        mixed[i + 3] = Most;
                        continue;
                    }
                    double solid = 1 - differ / 765.0, u = under[i + 3] / 255.0 * (100 - clear) / 100, all = solid + u * (1 - solid);
                    for (int c = 0; c < 3; c++)
                    {
                        double own = 1 - (white[f + c] - black[f + c]) / 255.0, color = own > 0.004 ? Math.Min(255, black[f + c] / own) : 0;
                        mixed[i + c] = (byte)Math.Round((color * solid + under[i + c] * u * (1 - solid)) / all);
                    }
                    mixed[i + 3] = (byte)Math.Min(Most, Math.Round(all * 255));
                }
            }
            return mixed;
        }

        public static byte[] Bytes(Bitmap b)
        {
            BitmapData d = b.LockBits(new Rectangle(Point.Empty, b.Size), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            try
            {
                byte[] all = new byte[d.Stride * b.Height];
                Marshal.Copy(d.Scan0, all, 0, all.Length);
                return all;
            }
            finally { b.UnlockBits(d); }
        }

        public static Bitmap Picture(byte[] pixels, Size size)
        {
            Bitmap b = new Bitmap(size.Width, size.Height, PixelFormat.Format32bppArgb);
            BitmapData d = b.LockBits(new Rectangle(Point.Empty, size), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
            try { Marshal.Copy(pixels, 0, d.Scan0, pixels.Length); }
            finally { b.UnlockBits(d); }
            return b;
        }

        [ComImport, Guid("3050F669-98B5-11CF-BB82-00AA00BDCE0B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IElementRender { void DrawToDC(IntPtr to); }
    }
}
