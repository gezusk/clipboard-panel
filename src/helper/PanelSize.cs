// The panel's size. The page says which edge was pressed and then asks for the size many times a second. The helper watches
// the mouse, because in the sidebar the page may never hear that the button was let go.
using System;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace ClipboardPanel
{
    public partial class Panel
    {
        // Tests replace these: the usable part of the gadget's screen, and where the gadget is installed.
        [ComVisible(false)] public Func<Rectangle> RoomFor;
        [ComVisible(false)] public string GadgetFolder = InstalledIn();

        private Painter painter;
        private Sizer sizer;              // while an edge is dragged
        private Size before, sizeNow;     // when the drag began, and now
        private DateTime cornerAt;        // the last press on the corner that didn't become a drag, and where
        private Point cornerWhere;

        private Rectangle ScreenRoom()
        {
            if (RoomFor != null) return RoomFor();
            return (window == IntPtr.Zero ? Screen.PrimaryScreen : Screen.FromHandle(window)).WorkingArea;
        }

        // How tall the screen lets the panel be. The page looks for changes, such as after a change of monitor.
        public int Room()
        {
            try { return ScreenRoom().Height; }
            catch (Exception) { return 0; }
        }

        public string StartResize(string edge)
        {
            return Try(delegate
            {
                Point at = Pointer();
                Rectangle room = ScreenRoom();
                Preview.Close();
                Sizer next = new Sizer(before = sizeNow = Sizer.Fit(new Size(settings.Width, settings.Height), room), at, edge);
                Size near = SystemInformation.DoubleClickSize;
                bool twice = edge == "corner" && Now - cornerAt <= TimeSpan.FromMilliseconds(SystemInformation.DoubleClickTime)
                    && Math.Abs(at.X - cornerWhere.X) <= near.Width && Math.Abs(at.Y - cornerWhere.Y) <= near.Height;
                cornerAt = edge == "corner" && !twice ? Now : DateTime.MinValue;
                cornerWhere = at;
                sizer = twice ? null : next;
                if (twice) KeepSize(new Size(Settings.UsualWidth, Settings.UsualHeight));
                return Done;
            });
        }

        // The size now, and whether that's final. Once it is, there's a picture for the background.
        public string PanelSize()
        {
            return Try(delegate
            {
                Rectangle room = ScreenRoom();
                if (sizer != null && LeftDown())
                {
                    sizeNow = sizer.At(Pointer(), room);
                    return Json(Map("width", sizeNow.Width, "height", sizeNow.Height, "done", false));
                }
                if (sizer != null)
                {
                    sizer = null;
                    if (sizeNow != before)
                    {
                        cornerAt = DateTime.MinValue;
                        KeepSize(sizeNow);
                    }
                }
                Size size = SizeNow();
                return Json(Map("width", size.Width, "height", size.Height, "done", true, "background", Drawing.Background(Shown, size)));
            });
        }

        private void KeepSize(Size size)
        {
            settings.Width = size.Width;
            settings.Height = size.Height;
            if (Shown.Wallpaper != "") looks++; // a different part of the picture is behind the text
            if (!settingsFile.Trusted) return; // saving now would make the starting settings count, and could clear clips
            try { settingsFile.Save(settings); }
            catch (Exception) { Say("The new size couldn't be saved", NoticeSeconds); }
        }

        // "" when the helper wasn't loaded from a file, as in the tests.
        private static string InstalledIn()
        {
            string file = Assembly.GetExecutingAssembly().Location;
            return file == "" ? "" : Path.GetDirectoryName(file);
        }
    }
}
