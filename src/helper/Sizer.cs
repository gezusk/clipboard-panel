// Works out the panel's size while one of its edges is dragged.
using System;
using System.Drawing;

namespace ClipboardPanel
{
    public class Sizer
    {
        private readonly Size start;
        private readonly Point from;
        private readonly bool wide, tall;

        // The edge is right, bottom or corner.
        public Sizer(Size start, Point mouse, string edge)
        {
            wide = edge == "right" || edge == "corner";
            tall = edge == "bottom" || edge == "corner";
            if (!wide && !tall) throw new ArgumentException("Unknown edge.");
            this.start = start;
            from = mouse;
        }

        public Size At(Point mouse, Rectangle screen)
        {
            return Fit(new Size(start.Width + (wide ? mouse.X - from.X : 0), start.Height + (tall ? mouse.Y - from.Y : 0)), screen);
        }

        // Keeps a size inside the limits and the usable part of the screen.
        public static Size Fit(Size s, Rectangle screen)
        {
            return new Size(Between(s.Width, Settings.LeastWidth, Math.Min(Settings.MostWidth, screen.Width)), Between(s.Height, Settings.LeastHeight, screen.Height));
        }

        private static int Between(int n, int least, int most) { return Math.Max(least, Math.Min(most, n)); }
    }
}
