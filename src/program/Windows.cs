// The two windows of the panel, and what they ask of Windows itself.
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

namespace ClipboardPanel
{
    // Shows a picture that can be see-through in places. It's always right behind the page's window, and only there while the
    // panel is see-through.
    public class PictureWindow : Form
    {
        public PictureWindow()
        {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            Text = "Clipboard Panel";
        }

        protected override bool ShowWithoutActivation { get { return true; } }
        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams p = base.CreateParams;
                p.ExStyle |= Win.NotOnTaskbar | Win.Layered | Win.NeverActive;
                return p;
            }
        }

        // Pixels are blue, green, red and how solid. Windows wants the colors already weakened by that.
        public static byte[] Weakened(byte[] pixels)
        {
            byte[] w = new byte[pixels.Length];
            for (int i = 0; i < w.Length; i += 4)
            {
                int solid = pixels[i + 3];
                if (solid == 0) continue;
                w[i] = (byte)((pixels[i] * solid + 127) / 255);
                w[i + 1] = (byte)((pixels[i + 1] * solid + 127) / 255);
                w[i + 2] = (byte)((pixels[i + 2] * solid + 127) / 255);
                w[i + 3] = (byte)solid;
            }
            return w;
        }

        public bool Put(byte[] pixels, Size size)
        {
            byte[] w = Weakened(pixels);
            Win.BitmapInfo info = new Win.BitmapInfo { Size = 40, Width = size.Width, Height = -size.Height, Planes = 1, Bits = 32 }; // minus: the top row comes first
            IntPtr dc = Win.CreateCompatibleDC(IntPtr.Zero), memory, bitmap = Win.CreateDIBSection(dc, ref info, 0, out memory, IntPtr.Zero, 0), old = IntPtr.Zero;
            try
            {
                if (bitmap == IntPtr.Zero) return false;
                Marshal.Copy(w, 0, memory, w.Length);
                old = Win.SelectObject(dc, bitmap);
                Point from = Point.Empty;
                Win.Blend blend = new Win.Blend { Alpha = 255, Format = 1 };
                return Win.UpdateLayeredWindow(Handle, IntPtr.Zero, IntPtr.Zero, ref size, dc, ref from, 0, ref blend, 2);
            }
            finally
            {
                if (old != IntPtr.Zero) Win.SelectObject(dc, old);
                if (bitmap != IntPtr.Zero) Win.DeleteObject(bitmap);
                Win.DeleteDC(dc);
            }
        }
    }

    internal static class Win
    {
        public const int NotOnTaskbar = 0x80, Layered = 0x80000, NeverActive = 0x08000000;
        public const uint KeepSize = 0x1, KeepPlace = 0x2, KeepOrder = 0x4, NoActivate = 0x10, ShowIt = 0x40, OwnerToo = 0x200;
        public static readonly IntPtr Front = IntPtr.Zero, OnTop = new IntPtr(-1), NotOnTop = new IntPtr(-2);

        [StructLayout(LayoutKind.Sequential)] public struct Blend { public byte Op, Flags, Alpha, Format; }
        [StructLayout(LayoutKind.Sequential)] public struct BitmapInfo { public int Size, Width, Height; public short Planes, Bits; public int Compression, ImageSize, X, Y, Used, Important, Colors; }

        [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
        [DllImport("user32.dll")] public static extern IntPtr BeginDeferWindowPos(int many);
        [DllImport("user32.dll")] public static extern IntPtr DeferWindowPos(IntPtr all, IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
        [DllImport("user32.dll")] public static extern bool EndDeferWindowPos(IntPtr all);
        [DllImport("user32.dll")] public static extern bool SetLayeredWindowAttributes(IntPtr window, uint key, byte alpha, uint flags);
        [DllImport("user32.dll")] public static extern bool UpdateLayeredWindow(IntPtr window, IntPtr to, IntPtr at, ref Size size, IntPtr from, ref Point start, int key, ref Blend blend, int flags);
        [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr window, uint which);
        [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr window, int message, IntPtr a, IntPtr b);
        [DllImport("user32.dll")] public static extern IntPtr SetFocus(IntPtr window);
        [DllImport("user32.dll")] public static extern IntPtr GetFocus();
        [DllImport("user32.dll")] public static extern bool IsChild(IntPtr parent, IntPtr window);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr window, StringBuilder name, int most);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string kind, string title);
        [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleDC(IntPtr like);
        [DllImport("gdi32.dll")] public static extern IntPtr CreateDIBSection(IntPtr dc, ref BitmapInfo info, uint use, out IntPtr memory, IntPtr section, uint offset);
        [DllImport("gdi32.dll")] public static extern IntPtr SelectObject(IntPtr dc, IntPtr what);
        [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr what);
        [DllImport("gdi32.dll")] public static extern bool DeleteDC(IntPtr dc);
        [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr window, int which, ref int value, int size);

        public static string KindOf(IntPtr window)
        {
            StringBuilder s = new StringBuilder(100);
            GetClassName(window, s, s.Capacity);
            return s.ToString();
        }
    }

    // Show desktop (Win+D) puts the desktop in front of every window, the panel too. The panel belongs on the desktop, so it's
    // put in front of it until another program is used.
    public static class Desktop
    {
        public static bool Is(string kind) { return kind == "Progman" || kind == "WorkerW"; }

        // Whether the panel is behind the desktop. Above: the window in front of the one given.
        public static bool Covers(IntPtr desktop, IntPtr panel, Func<IntPtr, IntPtr> above)
        {
            int most = 5000; // windows come and go meanwhile, so this can't be left to run on
            for (IntPtr w = desktop; w != IntPtr.Zero && most-- > 0; w = above(w)) if (w == panel) return false;
            return most > 0;
        }
    }
}
