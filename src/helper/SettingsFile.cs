// Keeps the settings in settings.json, with the copy before it in settings.bak. They aren't encrypted, because no clips,
// names or searches are in them.
using System;
using System.IO;
using System.Text;

namespace ClipboardPanel
{
    public class SettingsFile
    {
        private readonly string folder, path, backup;

        // False when there are settings but they couldn't be read. Nothing may be cleared by them then: "Never" may have been
        // chosen. Saving from the settings window makes it true again.
        public bool Trusted { get; private set; }

        public SettingsFile(string folder)
        {
            this.folder = folder;
            path = Path.Combine(folder, "settings.json");
            backup = Path.Combine(folder, "settings.bak");
        }

        public Settings Load()
        {
            Trusted = true;
            try
            {
                string now = ReadText(path), before = ReadText(backup);
                if (now != null && Settings.IsSound(now)) return Settings.Read(now);
                if (before != null && Settings.IsSound(before))
                {
                    if (now != null) File.Delete(path); // damaged, and must not replace the good copy on the next save
                    return Settings.Read(before);
                }
                Trusted = now == null && before == null;
            }
            catch (Exception) { Trusted = false; } // for example, held by another program
            return new Settings();
        }

        public void Save(Settings s)
        {
            Directory.CreateDirectory(folder);
            string fresh = path + ".new";
            byte[] b = new UTF8Encoding(false).GetBytes(s.Write());
            Store.Retry(delegate
            {
                using (FileStream f = new FileStream(fresh, FileMode.Create, FileAccess.Write))
                {
                    f.Write(b, 0, b.Length);
                    f.Flush(true);
                }
                if (File.Exists(path)) File.Replace(fresh, path, backup);
                else File.Move(fresh, path);
            });
            Trusted = true;
        }

        private static string ReadText(string path)
        {
            string s = null;
            Store.Retry(delegate
            {
                try { s = File.ReadAllText(path); }
                catch (FileNotFoundException) { }
                catch (DirectoryNotFoundException) { }
            });
            return s;
        }
    }
}
