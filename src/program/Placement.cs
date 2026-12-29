// Works out where the panel goes, so all of it can always be reached.
using System;
using System.Drawing;

namespace ClipboardPanel
{
    public static class Placement
    {
        private const int Gap = 8;

        // The nearest place to the one wanted that's fully on a screen. Screens are given as their usable parts, the main one first.
        public static Rectangle Keep(Rectangle wanted, Rectangle[] screens)
        {
            if (screens.Length == 0) return wanted;
            Rectangle s = ScreenFor(wanted, screens);
            Size size = new Size(Math.Min(wanted.Width, s.Width), Math.Min(wanted.Height, s.Height));
            return new Rectangle(Between(wanted.X, s.Left, s.Right - size.Width), Between(wanted.Y, s.Top, s.Bottom - size.Height), size.Width, size.Height);
        }

        // The screen that has most of it, or else the nearest one.
        public static Rectangle ScreenFor(Rectangle wanted, Rectangle[] screens)
        {
            Rectangle best = screens[0];
            long most = -1, nearest = long.MaxValue;
            foreach (Rectangle s in screens)
            {
                Rectangle on = Rectangle.Intersect(s, wanted);
                long area = (long)on.Width * on.Height, x = Away(wanted.Left, wanted.Right, s.Left, s.Right), y = Away(wanted.Top, wanted.Bottom, s.Top, s.Bottom), away = x * x + y * y;
                if (area < most || area == most && away >= nearest) continue;
                best = s;
                most = area;
                nearest = away;
            }
            return best;
        }

        // The right edge of the main screen.
        public static Point Start(Size size, Rectangle[] screens)
        {
            return screens.Length == 0 ? Point.Empty : new Point(screens[0].Right - size.Width - Gap, screens[0].Top + Gap);
        }

        // Beside the panel, on the side with more room.
        public static Point Beside(Rectangle panel, Size size, Rectangle screen)
        {
            int x = screen.Right - panel.Right >= panel.Left - screen.Left ? panel.Right + Gap : panel.Left - Gap - size.Width;
            return new Point(Between(x, screen.Left, screen.Right - size.Width), Between(panel.Top, screen.Top, screen.Bottom - size.Height));
        }

        private static long Away(int a1, int a2, int b1, int b2) { return Math.Max(0, Math.Max(b1 - a2, a1 - b2)); }
        private static int Between(int n, int least, int most) { return Math.Max(least, Math.Min(most, n)); }
    }
}
