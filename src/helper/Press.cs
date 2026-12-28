// Decides whether a press of the mouse button is a click or the start of a drag.
// In the sidebar the page is only sure to hear the press, so the helper watches what the mouse does next.
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace ClipboardPanel
{
    public class Press
    {
        public enum Outcome { Waiting, Click, Drag }

        private const int DragDistance = 5;
        private const int LeftButton = 1, RightButton = 2, MiddleButton = 4;
        private readonly Point start;
        private bool decided;

        public Press(Point start) { this.start = start; }

        // Gives Click or Drag once, and Waiting before and after that.
        public Outcome Look(bool down, Point at)
        {
            if (decided) return Outcome.Waiting;
            bool moved = Math.Abs(at.X - start.X) >= DragDistance || Math.Abs(at.Y - start.Y) >= DragDistance;
            if (down && !moved) return Outcome.Waiting;
            decided = true;
            return down ? Outcome.Drag : Outcome.Click;
        }

        // The main button is the right one when Windows is set up for the left hand.
        public static bool MainButtonDown()
        {
            return IsDown(SystemInformation.MouseButtonsSwapped ? RightButton : LeftButton);
        }

        public static bool AnyButtonDown() { return IsDown(LeftButton) || IsDown(RightButton) || IsDown(MiddleButton); }

        // Asks for the button or key itself. The usual way goes by mouse messages, and the sidebar doesn't always pass those on.
        internal static bool IsDown(int button) { return (GetAsyncKeyState(button) & 0x8000) != 0; }

        [DllImport("user32.dll")] private static extern short GetAsyncKeyState(int key);
    }
}
