// Clipboard Panel as its own program. Only one runs at a time: opening it again shows the one that's there.
using System;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Clipboard Panel")]
[assembly: AssemblyProduct("Clipboard Panel")]
[assembly: AssemblyDescription("Keeps what you copy, sorted into tabs")]

namespace ClipboardPanel
{
    public static class Program
    {
        private const string Name = "ClipboardPanel", Shown = "Clipboard Panel";
        private const int CloseSeconds = 15;

        [STAThread]
        public static int Main(string[] words)
        {
            string me = Assembly.GetExecutingAssembly().Location;
            if (me == "") return 1; // only in the tests, which must never install anything for real
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Places places = Places.Real();
            Setup setup = new Setup(places, me)
            {
                Ask = (text, usual) => MessageBox.Show(text, Shown, MessageBoxButtons.YesNo, MessageBoxIcon.Question, usual ? MessageBoxDefaultButton.Button1 : MessageBoxDefaultButton.Button2) == DialogResult.Yes,
                Say = text => MessageBox.Show(text, Shown, MessageBoxButtons.OK, MessageBoxIcon.Information),
                Launch = program => { using (System.Diagnostics.Process.Start(program)) { } },
                CloseRunning = () => CloseRunning(Name, CloseSeconds)
            };
            if (words.Length > 0 && words[0] == "--remove")
            {
                setup.Remove();
                return 0;
            }
            return setup.Open() ? Run(Name, places.Clips, setup) : 0;
        }

        // Asks the panel that's open to close, and waits until it has saved everything.
        public static bool CloseRunning(string name, int seconds)
        {
            Mutex one;
            if (!Mutex.TryOpenExisting(@"Local\" + name, out one)) return true;
            using (one)
            using (EventWaitHandle close = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\" + name + " close"))
            {
                close.Set();
                try { if (!one.WaitOne(TimeSpan.FromSeconds(seconds))) return false; }
                catch (AbandonedMutexException) { } // it's gone, without saying so
                one.ReleaseMutex();
                return true;
            }
        }

        // The panel itself.
        public static int Run(string name, string folder, Setup setup) { return Run(name, folder, setup, null); }

        // The tests give it a window that's off the screen, and then there's no icon by the clock either.
        public static int Run(string name, string folder, Setup setup, Func<string, PanelWindow> make)
        {
            bool first;
            using (Mutex one = new Mutex(true, @"Local\" + name, out first))
            using (EventWaitHandle show = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\" + name + " show"))
            using (EventWaitHandle close = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\" + name + " close"))
            {
                if (!first)
                {
                    show.Set();
                    return 0;
                }
                close.Reset();
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
                string pages = Path.Combine(folder, "page");
                try { PageFiles.Unpack(pages); }
                catch (Exception ex)
                {
                    MessageBox.Show("Clipboard Panel couldn't write its own files to\n" + pages + "\n\n(" + ex.GetType().Name + ")", Shown, MessageBoxButtons.OK, MessageBoxIcon.Error);
                    return 1;
                }
                using (Icon small = SmallIcon())
                using (PanelWindow window = make != null ? make(pages) : new PanelWindow(new Panel { DataFolder = folder }, pages) { SmallIcon = small })
                using (NotifyIcon icon = new NotifyIcon { Text = Shown, Icon = small })
                {
                    Application.ThreadException += delegate(object sender, ThreadExceptionEventArgs e) { window.Panel.Warn("Something went wrong (" + e.Exception.GetType().Name + ")"); };
                    PanelMenu menu = new PanelMenu(window, setup, window.Close);
                    window.Panel.OwnMenu = menu.Open;
                    icon.MouseUp += delegate(object sender, MouseEventArgs e)
                    {
                        if (e.Button == MouseButtons.Left) window.ShowPanel();
                        if (e.Button == MouseButtons.Right) menu.OpenSoon();
                    };
                    window.FormClosed += delegate { Application.ExitThread(); };
                    window.Open();
                    icon.Visible = make == null;
                    RegisteredWaitHandle asked = When(show, window, window.ShowPanel), leaving = When(close, window, window.Close);
                    Application.Run();
                    icon.Visible = false;
                    asked.Unregister(null);
                    leaving.Unregister(null);
                }
                one.ReleaseMutex();
                return 0;
            }
        }

        // Another copy asked for this.
        private static RegisteredWaitHandle When(EventWaitHandle asked, Control window, Action act)
        {
            return ThreadPool.RegisterWaitForSingleObject(asked, delegate
            {
                try { window.BeginInvoke(act); }
                catch (InvalidOperationException) { } // it's just closing
            }, null, Timeout.Infinite, false);
        }

        private static Icon SmallIcon()
        {
            using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("icon.ico")) return new Icon(s, SystemInformation.SmallIconSize);
        }
    }

    // The page and its pictures are inside the program. The engine that shows them can only read files, so they're written out
    // at the start, and put back as they were if anything about them has changed.
    public static class PageFiles
    {
        private const string Start = "page/";

        public static void Unpack(string folder)
        {
            Assembly me = Assembly.GetExecutingAssembly();
            foreach (string name in me.GetManifestResourceNames())
            {
                if (!name.StartsWith(Start, StringComparison.Ordinal)) continue;
                string path = Path.Combine(folder, name.Substring(Start.Length).Replace('/', '\\'));
                byte[] want;
                using (Stream s = me.GetManifestResourceStream(name))
                using (MemoryStream m = new MemoryStream())
                {
                    s.CopyTo(m);
                    want = m.ToArray();
                }
                if (Same(path, want)) continue;
                Directory.CreateDirectory(Path.GetDirectoryName(path));
                File.WriteAllBytes(path, want);
            }
        }

        private static bool Same(string path, byte[] want)
        {
            if (!File.Exists(path) || new FileInfo(path).Length != want.Length) return false;
            byte[] now = File.ReadAllBytes(path);
            for (int i = 0; i < want.Length; i++) if (now[i] != want[i]) return false;
            return true;
        }
    }
}
