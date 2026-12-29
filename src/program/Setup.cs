// Installing, updating and removing the program, for this user only. Every folder and registry key it uses is in Places, so
// the tests can give it made-up ones.
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32;

namespace ClipboardPanel
{
    public class Places
    {
        public string Program;     // the installed ClipboardPanel.exe
        public string StartMenu;   // the entry on the Start menu
        public string Clips;       // the saved clips and settings
        public string Removed;     // where the program goes when it's removed, as it can't delete itself while it runs
        public string RunKey, ApprovedKey, AppsKey; // in the current user's part of the registry

        public static Places Real()
        {
            string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            return new Places
            {
                Program = Path.Combine(local, @"Programs\Clipboard Panel\ClipboardPanel.exe"),
                StartMenu = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "Clipboard Panel.lnk"),
                Clips = Path.Combine(local, "ClipboardPanel"),
                Removed = Path.Combine(Path.GetTempPath(), "ClipboardPanel-removed.exe"),
                RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run",
                ApprovedKey = @"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run",
                AppsKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\ClipboardPanel"
            };
        }
    }

    public class Setup
    {
        private const string Name = "Clipboard Panel";

        public Func<string, bool, bool> Ask; // Yes or No, and which one Enter gives
        public Action<string> Say;
        public Action<string> Launch;
        public Func<bool> CloseRunning;     // false if it's still open after a while
        public double WaitSeconds = 10;     // for Windows to let go of a program that has just closed
        private readonly Places at;
        private readonly string me;

        public Setup(Places places, string program)
        {
            at = places;
            me = program;
        }

        // ---- Opening. True when this copy is the installed one, and should be the panel.
        public bool Open()
        {
            if (string.Equals(Path.GetFullPath(me), Path.GetFullPath(at.Program), StringComparison.OrdinalIgnoreCase)) return true;
            Version mine = VersionOf(me), there = Installed();
            if (there != null && there > mine)
            {
                Say("A newer Clipboard Panel (" + there + ") is already installed, so nothing was changed.");
                return false;
            }
            if (there == null || there < mine)
            {
                if (there == null && !Ask("Install Clipboard Panel?\n\nIt's added to the Start menu and starts with Windows. You can turn that off in its menu.", true)) return false;
                if (!CloseRunning())
                {
                    Say("Clipboard Panel is still open, so nothing was changed. Close it, then open this again.");
                    return false;
                }
                try { Install(there == null); }
                catch (Exception ex)
                {
                    Say("Clipboard Panel couldn't be installed. (" + ex.GetType().Name + ")");
                    if (there != null) Launch(at.Program); // the old one, which was closed for this
                    return false;
                }
            }
            Launch(at.Program);
            return false;
        }

        // None if it isn't there, or if installing it was cut off. The entry in the list of installed apps is made last.
        public Version Installed()
        {
            using (RegistryKey k = Registry.CurrentUser.OpenSubKey(at.AppsKey)) if (k == null || k.GetValue("DisplayVersion") == null) return null;
            return File.Exists(at.Program) ? VersionOf(at.Program) : null;
        }

        private static Version VersionOf(string program)
        {
            Version v;
            return Version.TryParse(FileVersionInfo.GetVersionInfo(program).FileVersion, out v) ? v : new Version(0, 0);
        }

        public void Install(bool first)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(at.Program));
            byte[] program = File.ReadAllBytes(me);
            string fresh = at.Program + ".new";
            File.WriteAllBytes(fresh, program);
            // In one step, so there's always a whole program there, the old one or the new one.
            for (Stopwatch waited = Stopwatch.StartNew(); ; System.Threading.Thread.Sleep(100))
            {
                try
                {
                    if (File.Exists(at.Program)) File.Replace(fresh, at.Program, null);
                    else File.Move(fresh, at.Program);
                    break;
                }
                catch (Exception ex)
                {
                    if (!(ex is IOException || ex is UnauthorizedAccessException) || waited.Elapsed.TotalSeconds > WaitSeconds) throw;
                }
            }
            Directory.CreateDirectory(Path.GetDirectoryName(at.StartMenu));
            Shortcut.Make(at.StartMenu, at.Program, "Keeps what you copy, sorted into tabs");
            if (first) StartsWithWindows = true;
            using (RegistryKey k = Registry.CurrentUser.CreateSubKey(at.AppsKey))
            {
                k.SetValue("DisplayName", Name);
                k.SetValue("DisplayIcon", at.Program);
                k.SetValue("InstallLocation", Path.GetDirectoryName(at.Program));
                k.SetValue("UninstallString", "\"" + at.Program + "\" --remove");
                k.SetValue("EstimatedSize", program.Length / 1024, RegistryValueKind.DWord);
                k.SetValue("NoModify", 1, RegistryValueKind.DWord);
                k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                k.SetValue("DisplayVersion", VersionOf(at.Program).ToString());
            }
        }

        // ---- Starting with Windows. It can also be turned off in Task Manager or Windows' settings, which is kept apart.
        public bool StartsWithWindows
        {
            get
            {
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(at.RunKey)) if (k == null || k.GetValue(Name) == null) return false;
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(at.ApprovedKey))
                {
                    byte[] said = k == null ? null : k.GetValue(Name) as byte[];
                    return said == null || said.Length == 0 || (said[0] & 1) == 0; // odd: turned off there
                }
            }
            set
            {
                using (RegistryKey k = Registry.CurrentUser.CreateSubKey(at.RunKey))
                {
                    if (value) k.SetValue(Name, "\"" + at.Program + "\"");
                    else k.DeleteValue(Name, false);
                }
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(at.ApprovedKey, true)) if (k != null) k.DeleteValue(Name, false);
            }
        }

        // ---- Removing
        public void Remove()
        {
            if (!Ask("Remove Clipboard Panel from this PC?\n\nYour saved clips stay, unless you choose to delete them next.", false)) return;
            bool clipsToo = Directory.Exists(at.Clips) && Ask("Delete your saved clips, pins and settings too?\n\nThis can't be undone. Choose No to keep them.", false);
            if (!CloseRunning())
            {
                Say("Clipboard Panel is still open, so nothing was removed. Close it, then try again.");
                return;
            }
            // The gadget may have them.
            if (clipsToo && InUse())
            {
                Say("Your saved clips are open in the Clipboard Panel gadget, so nothing was removed. Close the gadget, then try again.");
                return;
            }
            try
            {
                Remove(clipsToo);
                Say(clipsToo ? "Clipboard Panel and your saved clips were removed." : "Clipboard Panel was removed. Your saved clips are still on this PC.");
            }
            catch (Exception ex) { Say("Not all of Clipboard Panel could be removed. (" + ex.GetType().Name + ")"); }
        }

        private bool InUse()
        {
            string held = Path.Combine(at.Clips, "panel.lock");
            if (!File.Exists(held)) return false;
            try { using (new FileStream(held, FileMode.Open, FileAccess.ReadWrite, FileShare.None)) return false; }
            catch (IOException) { return true; }
        }

        public void Remove(bool clipsToo)
        {
            StartsWithWindows = false;
            File.Delete(at.StartMenu);
            string pages = Path.Combine(at.Clips, "page");
            if (clipsToo && Directory.Exists(at.Clips)) Directory.Delete(at.Clips, true);
            else if (Directory.Exists(pages)) Directory.Delete(pages, true);
            File.Delete(at.Program + ".new");
            if (File.Exists(at.Program))
            {
                // Windows doesn't delete a program that's running, but it can be moved.
                string to = File.Exists(at.Removed) && !Gone(at.Removed) ? at.Removed + "." + Guid.NewGuid().ToString("N") : at.Removed;
                File.Move(at.Program, to);
                Gone(to);
            }
            string folder = Path.GetDirectoryName(at.Program);
            if (Directory.Exists(folder) && !Directory.EnumerateFileSystemEntries(folder).Any()) Directory.Delete(folder);
            Registry.CurrentUser.DeleteSubKeyTree(at.AppsKey, false); // last, so it can be tried again from the list of apps
        }

        private static bool Gone(string path)
        {
            try { File.Delete(path); return true; }
            catch (Exception) { return false; }
        }
    }

    // Makes a Start menu entry.
    internal static class Shortcut
    {
        public static void Make(string file, string program, string about)
        {
            IShellLinkW link = (IShellLinkW)new ShellLink();
            try
            {
                link.SetPath(program);
                link.SetWorkingDirectory(Path.GetDirectoryName(program));
                link.SetDescription(about);
                ((System.Runtime.InteropServices.ComTypes.IPersistFile)link).Save(file, true);
            }
            finally { Marshal.FinalReleaseComObject(link); }
        }

        [ComImport, Guid("00021401-0000-0000-C000-000000000046")] private class ShellLink { }

        [ComImport, Guid("000214F9-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IShellLinkW
        {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder path, int most, IntPtr found, uint flags);
            void GetIDList(out IntPtr list);
            void SetIDList(IntPtr list);
            void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder text, int most);
            void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string text);
            void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder folder, int most);
            void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string folder);
            void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder words, int most);
            void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string words);
            void GetHotkey(out short keys);
            void SetHotkey(short keys);
            void GetShowCmd(out int how);
            void SetShowCmd(int how);
            void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder file, int most, out int which);
            void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string file, int which);
            void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string file, uint zero);
            void Resolve(IntPtr window, uint flags);
            void SetPath([MarshalAs(UnmanagedType.LPWStr)] string file);
        }
    }
}
