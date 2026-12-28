// Opens clips: default programs and their icons, temporary copies, File Explorer and Open With.
//
// Only three things are ever run: web links, temporary copies made here, and copied picture, audio and video files.
// Anything else is only shown in File Explorer, or goes through Windows' own Open With window.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Win32;

namespace ClipboardPanel
{
    public class Browser
    {
        public readonly string Name, Program;
        public Browser(string name, string program) { Name = name; Program = program; }
    }

    public class Opener
    {
        public const string Missing = "Can't find this file";
        private const int IconSize = 24;
        private static readonly string[] CopyNames = { "Clip.txt", "Clip.png" };
        private static readonly Regex CopyFolder = new Regex(@"^[0-9a-f]{32}\z");

        public string Folder; // where temporary copies go

        // Everything that opens something. Tests replace these.
        public Action<string> Run = RunReally;
        public Action<string, string> RunWith = RunReallyWith;
        public Action<string> ShowInExplorer = ShowReally;
        public Action<string> AskProgram = AskReally;
        public Func<string, bool> There = p => File.Exists(p) || Directory.Exists(p);
        public Func<Browser[]> Browsers = InstalledBrowsers;
        public Func<string, Bitmap> FindIcon = IconOf;

        private readonly Dictionary<string, byte[]> icons = new Dictionary<string, byte[]>();
        private readonly Dictionary<string, string> programs = new Dictionary<string, string>();

        // ---- Opening. These can be slow, so the panel calls them on a thread of their own.

        public void Open(Clip c, Payload p)
        {
            if (c.Look == Look.Text || c.Look == Look.Image) { Run(TempCopy(c, p)); return; }
            if (c.Look == Look.Link) { Run(LinkOf(p)); return; }
            CheckAllowed(c);
            string[] paths = PathsOf(p);
            string first = FirstThere(paths);
            Look look = Rules.LookOfFiles(new[] { first });
            bool media = look == Look.Picture || look == Look.Audio || look == Look.Video;
            if (paths.Length == 1 && media) Run(first);
            else ShowInExplorer(first);
        }

        public void OpenWith(Clip c, Payload p)
        {
            AskProgram(c.Look == Look.Text || c.Look == Look.Image ? TempCopy(c, p) : FirstThere(PathsOf(p)));
        }

        public void OpenLinkWith(Browser b, Payload p) { RunWith(b.Program, LinkOf(p)); }

        public static string[] PathsOf(Payload p)
        {
            byte[] b;
            return p.Formats.TryGetValue("files", out b) ? Encoding.Unicode.GetString(b).Split('\n') : new string[0];
        }

        private string FirstThere(string[] paths)
        {
            string first = paths.FirstOrDefault(p => IsFullPath(p) && There(p));
            if (first == null) throw new PanelException(Missing);
            return first;
        }

        public static bool IsFullPath(string p)
        {
            return p.StartsWith(@"\\") || (p.Length >= 3 && char.IsLetter(p[0]) && p[1] == ':' && p[2] == '\\');
        }

        // Checked again here, and rewritten so that no quote in it can end the address early on a command line.
        private static string LinkOf(Payload p)
        {
            string text = Encoding.Unicode.GetString(p.Formats["text"]).Trim();
            if (!Rules.IsLink(text)) throw new PanelException("This link can't be opened");
            return new Uri(text).AbsoluteUri.Replace("\"", "%22");
        }

        private static void CheckAllowed(Clip c)
        {
            if (c.SecretUntil != null) throw new PanelException("Keep this clip before opening it");
        }

        // ---- Temporary copies. They aren't encrypted, because other programs have to read them.

        public string TempCopy(Clip c, Payload p)
        {
            CheckAllowed(c);
            bool picture = c.Look == Look.Image;
            string folder = Path.Combine(Folder, Clip.NewId());
            Directory.CreateDirectory(folder);
            string path = Path.Combine(folder, picture ? "Clip.png" : "Clip.txt");
            if (picture) File.WriteAllBytes(path, p.Formats["png"]);
            else File.WriteAllText(path, Encoding.Unicode.GetString(p.Formats["text"]), new UTF8Encoding(true));
            return path;
        }

        // Deletes copies over a day old, or every one made before now. Only our own two names are deleted, because a
        // program's Save As window starts in the copy's folder, and the user may have saved something there.
        public void ClearTemp(DateTime now, bool all)
        {
            if (!Directory.Exists(Folder)) return;
            DateTime before = all ? now : now.AddDays(-1);
            foreach (string folder in Directory.GetDirectories(Folder))
            {
                try
                {
                    if (!CopyFolder.IsMatch(Path.GetFileName(folder)) || Directory.GetCreationTimeUtc(folder) > before) continue;
                    foreach (string name in CopyNames) File.Delete(Path.Combine(folder, name));
                    if (!Directory.EnumerateFileSystemEntries(folder).Any()) Directory.Delete(folder);
                }
                catch (IOException) { } // still in use, so it's left for next time
                catch (UnauthorizedAccessException) { }
            }
        }

        // ---- Icons and program names. Keys are a file ending, "https", "http", "folder", or "." for a plain file.

        // A 24 x 24 PNG, or null when there's none.
        public byte[] IconPng(string key)
        {
            byte[] png;
            if (icons.TryGetValue(key, out png)) return png;
            try
            {
                using (Bitmap found = FindIcon(key))
                using (Bitmap small = new Bitmap(IconSize, IconSize))
                using (MemoryStream s = new MemoryStream())
                {
                    using (Graphics g = Graphics.FromImage(small))
                    {
                        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                        g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                        g.DrawImage(found, 0, 0, IconSize, IconSize);
                    }
                    small.Save(s, ImageFormat.Png);
                    png = s.ToArray();
                }
            }
            catch (Exception) { }
            icons[key] = png;
            return png;
        }

        // "" when Windows has no default program for it.
        public string ProgramFor(string key)
        {
            string name;
            if (!programs.TryGetValue(key, out name)) programs[key] = name = Association(key, 4); // ASSOCSTR_FRIENDLYAPPNAME
            return name;
        }

        private static string Association(string key, uint what)
        {
            uint length = 1024;
            StringBuilder b = new StringBuilder((int)length);
            return AssocQueryString(0x400, what, key, null, b, ref length) == 0 ? b.ToString() : "";
        }

        private static Bitmap IconOf(string key)
        {
            const uint icon = 0x100, byEnding = 0x10;
            bool link = key == "http" || key == "https";
            string name = link ? Association(key, 2) : key.StartsWith(".") && key.Length > 1 ? key : "file"; // ASSOCSTR_EXECUTABLE
            if (name == "") throw new FileNotFoundException();
            FileInfoNative info = new FileInfoNative();
            if (SHGetFileInfo(name, key == "folder" ? 0x10u : 0x80u, ref info, (uint)Marshal.SizeOf(info), link ? icon : icon | byEnding) == IntPtr.Zero || info.Icon == IntPtr.Zero)
                throw new FileNotFoundException();
            try { using (Icon i = Icon.FromHandle(info.Icon)) return i.ToBitmap(); }
            finally { DestroyIcon(info.Icon); }
        }

        // ---- The real thing

        private static void RunReally(string what)
        {
            AllowSetForegroundWindow(-1); // so the program can come to the front
            using (Process.Start(new ProcessStartInfo(what) { UseShellExecute = true })) { }
        }

        private static void RunReallyWith(string program, string link)
        {
            AllowSetForegroundWindow(-1);
            using (Process.Start(new ProcessStartInfo(program, "\"" + link + "\"") { UseShellExecute = false })) { }
        }

        private static void ShowReally(string path)
        {
            IntPtr item;
            uint unused;
            Marshal.ThrowExceptionForHR(SHParseDisplayName(path, IntPtr.Zero, out item, 0, out unused));
            try
            {
                AllowSetForegroundWindow(-1);
                Marshal.ThrowExceptionForHR(SHOpenFolderAndSelectItems(item, 0, IntPtr.Zero, 0));
            }
            finally { Marshal.FreeCoTaskMem(item); }
        }

        private static void AskReally(string path)
        {
            const int cancelled = unchecked((int)0x800704C7);
            OpenAsInfo info = new OpenAsInfo { File = path, Flags = 0x4 }; // OAIF_EXEC: open it with what's chosen
            AllowSetForegroundWindow(-1);
            int result = SHOpenWithDialog(IntPtr.Zero, ref info);
            if (result != cancelled) Marshal.ThrowExceptionForHR(result);
        }

        // The browsers Windows lists, without Internet Explorer, which only opens Edge now.
        private static Browser[] InstalledBrowsers()
        {
            Dictionary<string, Browser> found = new Dictionary<string, Browser>(StringComparer.OrdinalIgnoreCase);
            foreach (RegistryHive hive in new[] { RegistryHive.CurrentUser, RegistryHive.LocalMachine })
            {
                using (RegistryKey root = RegistryKey.OpenBaseKey(hive, RegistryView.Registry64))
                using (RegistryKey list = root.OpenSubKey(@"SOFTWARE\Clients\StartMenuInternet"))
                {
                    if (list == null) continue;
                    foreach (string id in list.GetSubKeyNames())
                    {
                        using (RegistryKey one = list.OpenSubKey(id))
                        using (RegistryKey command = one.OpenSubKey(@"shell\open\command"))
                        {
                            string name = one.GetValue("") as string, program = command == null ? null : command.GetValue("") as string;
                            if (string.IsNullOrEmpty(name) || program == null) continue;
                            program = program.Trim().Trim('"');
                            if (!IsFullPath(program) || !program.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) || !File.Exists(program)) continue;
                            if (Path.GetFileName(program).Equals("iexplore.exe", StringComparison.OrdinalIgnoreCase)) continue;
                            if (!found.ContainsKey(program)) found[program] = new Browser(name, program);
                        }
                    }
                }
            }
            return found.Values.OrderBy(b => b.Name).ToArray();
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct FileInfoNative
        {
            public IntPtr Icon;
            public int Index;
            public uint Attributes;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Name;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 80)] public string Type;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct OpenAsInfo
        {
            [MarshalAs(UnmanagedType.LPWStr)] public string File;
            [MarshalAs(UnmanagedType.LPWStr)] public string Class;
            public uint Flags;
        }

        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr SHGetFileInfo(string path, uint attributes, ref FileInfoNative info, uint size, uint flags);
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] private static extern int SHParseDisplayName(string name, IntPtr context, out IntPtr item, uint ask, out uint attributes);
        [DllImport("shell32.dll")] private static extern int SHOpenFolderAndSelectItems(IntPtr folder, uint count, IntPtr items, uint flags);
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] private static extern int SHOpenWithDialog(IntPtr parent, ref OpenAsInfo info);
        [DllImport("shlwapi.dll", CharSet = CharSet.Unicode)] private static extern int AssocQueryString(uint flags, uint what, string key, string extra, StringBuilder text, ref uint length);
        [DllImport("user32.dll")] private static extern bool DestroyIcon(IntPtr icon);
        [DllImport("user32.dll")] private static extern bool AllowSetForegroundWindow(int process);
    }
}
