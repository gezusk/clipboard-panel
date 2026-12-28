// Choosing a wallpaper in the settings window. Windows' own file picker is opened the same way as the menus: once the sidebar
// has finished with the click. The settings page then looks for the answer.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace ClipboardPanel
{
    public partial class Panel
    {
        private const string CantUsePicture = "This picture can't be used";

        // Asks for a picture file, and gives null or "" if none was picked. Tests replace it.
        [ComVisible(false)] public Func<string> PickFile;

        private Wallpaper walls = new Wallpaper("");
        private int picks;             // how often the picker has been closed
        private bool pickTaken;        // whether that gave a picture that can be used
        private string pickMessage = "";

        // A small picture of each wallpaper, by name. "own" is there only when the user has one.
        public string Wallpapers() { return Try(delegate { return Json(walls.Tiles()); }); }

        public string PickWallpaper()
        {
            return Try(delegate
            {
                ShowSoon(delegate
                {
                    pickTaken = false;
                    pickMessage = "";
                    try
                    {
                        string file = (PickFile ?? AskForPicture)();
                        if (string.IsNullOrEmpty(file)) return;
                        pickTaken = walls.Take(file);
                        if (!pickTaken) pickMessage = CantUsePicture;
                        else if (Shown.Wallpaper == "own") looks++;
                    }
                    finally { picks++; }
                });
                return Done;
            });
        }

        // "number" changes each time the picker closes.
        public string PickedWallpaper() { return Json(Map("number", picks, "taken", pickTaken, "message", pickMessage)); }

        private string AskForPicture()
        {
            using (OpenFileDialog d = new OpenFileDialog())
            {
                d.Title = "Choose a wallpaper";
                d.Filter = "Pictures (*.jpg, *.png, *.bmp)|*.jpg;*.jpeg;*.png;*.bmp";
                d.InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.MyPictures);
                d.RestoreDirectory = true;
                // In front of the settings window, which can't be used until this one closes.
                IntPtr front = InFrontNow();
                uint program;
                GetWindowThreadProcessId(front, out program);
                using (System.Diagnostics.Process me = System.Diagnostics.Process.GetCurrentProcess())
                    return d.ShowDialog(program == me.Id ? new Owner(front) : null) == DialogResult.OK ? d.FileName : null;
            }
        }

        private class Owner : IWin32Window
        {
            private readonly IntPtr handle;
            public Owner(IntPtr window) { handle = window; }
            public IntPtr Handle { get { return handle; } }
        }
        [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
    }
}
