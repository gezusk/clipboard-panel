// Moving the panel, its lock, and what the program's window does for it. The page says when an empty part is pressed. The
// helper watches the mouse from there, as it does for resizing.
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace ClipboardPanel
{
    public partial class Panel
    {
        // The program's window sets these. Without them, as in most tests, there's no window to move.
        [ComVisible(false)] public string DataFolder = "";
        [ComVisible(false)] public Func<Point> PlaceNow;
        [ComVisible(false)] public Action<Point, bool> MoveTo;         // true: the mouse was let go there
        [ComVisible(false)] public Action<Size, bool> SizeTo;          // true: the size is final
        [ComVisible(false)] public Func<byte[], Size, bool> ShowPicture; // the see-through picture, behind the page
        [ComVisible(false)] public Action<bool> HidePage;
        [ComVisible(false)] public Action OwnMenu;

        private bool locked;
        private readonly Timer moveTimer = new Timer { Interval = WatchMs };
        private Press movePress;          // null when nothing is being moved
        private bool moving;              // it's a drag by now, and not only a press
        private Point moveFrom, moveStart; // the mouse, and the panel, when it was pressed

        // What the page calls when it opens.
        public string Begin() { return Start(DataFolder); }

        // The page asks a few times a second, so it can hide what's dragged to resize.
        public bool Locked() { return locked; }

        [ComVisible(false)]
        public void Lock(bool on)
        {
            locked = on;
            if (on) StopMoving();
        }

        public string StartMove()
        {
            return TryAlways(delegate
            {
                if (locked || PlaceNow == null || sizer != null) return Done;
                Preview.Close();
                moveFrom = Pointer();
                moveStart = PlaceNow();
                movePress = new Press(moveFrom);
                moving = false;
                moveTimer.Start();
                return Done;
            });
        }

        private void WatchMove()
        {
            TryAlways(delegate
            {
                if (movePress == null) { moveTimer.Stop(); return Done; }
                bool down = LeftDown();
                Point at = Pointer();
                if (!moving)
                {
                    Press.Outcome outcome = movePress.Look(down, at);
                    if (outcome == ClipboardPanel.Press.Outcome.Waiting) return Done;
                    if (outcome == ClipboardPanel.Press.Outcome.Click) { StopMoving(); return Done; }
                    moving = true;
                }
                if (!down) StopMoving();
                MoveTo(new Point(moveStart.X + at.X - moveFrom.X, moveStart.Y + at.Y - moveFrom.Y), !down);
                return Done;
            });
        }

        private void StopMoving()
        {
            movePress = null;
            moving = false;
            moveTimer.Stop();
        }

        // A right-click on an empty part of the panel.
        public string PanelMenu()
        {
            return TryAlways(delegate
            {
                if (OwnMenu != null) ShowSoon(OwnMenu);
                return Done;
            });
        }

        // For the menu of the icon by the clock, so only one menu is ever open.
        [ComVisible(false)]
        public void OpenSoon(Action menu)
        {
            TryAlways(delegate { ShowSoon(menu); return Done; });
        }

        [ComVisible(false)] public bool IsPaused { get { return paused; } }
        [ComVisible(false)] public bool Running { get { return running; } } // false while something else has the clips open
        [ComVisible(false)] public int ClearNow { get { return running ? Shown.Clear : 0; } }
        [ComVisible(false)] public Color EdgeColor { get { return running ? Drawing.Edge(Shown, SizeNow()) : Color.Black; } }

        [ComVisible(false)]
        public void StopPreview()
        {
            try { Preview.Close(); }
            catch (Exception) { }
        }

        // For something that went wrong in the program around it. Never with what's in a clip.
        [ComVisible(false)]
        public void Warn(string text)
        {
            try { if (running) Say(text, NoticeSeconds); }
            catch (Exception) { }
        }

        // While an edge is dragged, the panel can't grow past the end of its screen.
        private Rectangle RoomToGrow()
        {
            Rectangle room = ScreenRoom();
            if (PlaceNow == null) return room;
            Point at = PlaceNow();
            return Rectangle.FromLTRB(at.X, at.Y, Math.Max(at.X, room.Right), Math.Max(at.Y, room.Bottom));
        }
    }
}
