// Saves the list and the clips, each file encrypted to the current Windows account.
// Only the background thread uses this after start-up, except LoadClip and LoadThumb, which only read.
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

namespace ClipboardPanel
{
    public class AlreadyOpenException : Exception
    {
        public AlreadyOpenException() : base("Your clips are open in the Clipboard Panel gadget. Close the gadget, and they'll show here") { }
    }

    public class State
    {
        public List<Clip> Clips = new List<Clip>();
        public bool Paused;
        public List<string> Folded = new List<string>(); // groups that are folded closed
        public bool SetAside; // the saved list couldn't be read and was renamed
    }

    public class Store : IDisposable
    {
        private const int ListVersion = 1;
        private static readonly Regex IdShape = new Regex(@"^[0-9a-f]{32}\z");
        private static readonly Regex SeveralFiles = new Regex(@"^\d+ (pictures|audio files|videos|folders|files|items)\z");
        private static readonly Regex ClipFile = new Regex(@"^([0-9a-f]{32})(\.thumb)?\.dat(\.new)?\z");
        // Dates on the files would show when each clip was copied, so every file gets the same one.
        private static readonly DateTime FileDate = new DateTime(2000, 6, 1, 0, 0, 0, DateTimeKind.Utc);

        private readonly string folder, clips, list, backup;
        private readonly FileStream held;

        public Store(string folder)
        {
            this.folder = folder;
            clips = Path.Combine(folder, "clips");
            list = Path.Combine(folder, "list.dat");
            backup = Path.Combine(folder, "list.bak");
            Directory.CreateDirectory(clips);
            try
            {
                held = new FileStream(Path.Combine(folder, "panel.lock"), FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None, 1, FileOptions.DeleteOnClose);
            }
            catch (IOException) { throw new AlreadyOpenException(); }
        }

        public void Dispose() { held.Dispose(); }

        public State Load()
        {
            State s = ReadList(list);
            if (s != null) return s;
            s = ReadList(backup);
            if (s != null)
            {
                File.Delete(list); // damaged, and must not replace the good backup on the next save
                return s;
            }
            bool found = File.Exists(list) || File.Exists(backup);
            SetAside(list);
            SetAside(backup);
            return new State { SetAside = found };
        }

        public void SaveList(State state)
        {
            List<object> rows = new List<object>();
            foreach (Clip c in state.Clips) rows.Add(Pack(c));
            Dictionary<string, object> d = new Dictionary<string, object>();
            d["version"] = ListVersion;
            d["paused"] = state.Paused;
            d["folded"] = state.Folded;
            d["clips"] = rows;
            Write(list, Encoding.UTF8.GetBytes(Json().Serialize(d)), backup);
        }

        public void SaveClip(string id, Payload payload, byte[] thumbPng)
        {
            CheckId(id);
            Write(ClipPath(id), payload.ToBytes(), null);
            if (thumbPng != null) Write(ThumbPath(id), thumbPng, null);
        }

        public Payload LoadClip(string id)
        {
            CheckId(id);
            byte[] b = null;
            try { b = Read(ClipPath(id)); }
            catch (CryptographicException) { }
            if (b == null) throw new InvalidDataException("This clip can't be read.");
            return Payload.FromBytes(b);
        }

        public byte[] LoadThumb(string id)
        {
            CheckId(id);
            try { return Read(ThumbPath(id)); }
            catch (CryptographicException) { return null; }
        }

        // The clips whose contents are here. It throws when the folder can't be read, so that's never mistaken for clips that are gone.
        public HashSet<string> Saved()
        {
            return new HashSet<string>(Directory.GetFiles(clips).Select(p => ClipFile.Match(Path.GetFileName(p))).Where(m => m.Success && !m.Groups[2].Success && !m.Groups[3].Success).Select(m => m.Groups[1].Value));
        }

        public void Delete(string id)
        {
            if (!IsId(id)) return;
            File.Delete(ClipPath(id));
            File.Delete(ThumbPath(id));
        }

        // Removes clip files that no listed clip owns. Once a list has been set aside, those files
        // may be the only copy of what was in it, so nothing is removed.
        public void RemoveStrays(State state)
        {
            if (state.SetAside || Directory.GetFiles(folder, "*.bad*").Length > 0) return;
            HashSet<string> owned = new HashSet<string>(state.Clips.Select(c => c.Id));
            foreach (string path in Directory.GetFiles(clips))
            {
                Match m = ClipFile.Match(Path.GetFileName(path));
                if (m.Success && (!owned.Contains(m.Groups[1].Value) || m.Groups[3].Success)) File.Delete(path);
            }
        }

        private static bool IsId(string id) { return id != null && IdShape.IsMatch(id); }
        private static void CheckId(string id) { if (!IsId(id)) throw new InvalidDataException("Unknown clip."); }
        private string ClipPath(string id) { return Path.Combine(clips, id + ".dat"); }
        private string ThumbPath(string id) { return Path.Combine(clips, id + ".thumb.dat"); }
        private static JavaScriptSerializer Json() { return new JavaScriptSerializer { MaxJsonLength = int.MaxValue }; }

        // Null when missing or damaged. A file that is only locked throws, so it's never mistaken for damage.
        private static State ReadList(string path)
        {
            byte[] b;
            try { b = Read(path); }
            catch (CryptographicException) { return null; }
            if (b == null) return null;
            try
            {
                Dictionary<string, object> d = (Dictionary<string, object>)Json().DeserializeObject(Encoding.UTF8.GetString(b));
                if ((int)d["version"] != ListVersion) return null;
                State s = new State { Paused = (bool)d["paused"] };
                if (d.ContainsKey("folded")) foreach (object g in (IEnumerable)d["folded"]) s.Folded.Add((string)g); // not in lists saved before stage 4
                foreach (object row in (IEnumerable)d["clips"]) s.Clips.Add(Unpack((Dictionary<string, object>)row));
                return s;
            }
            catch (Exception) { return null; }
        }

        private static Dictionary<string, object> Pack(Clip c)
        {
            Dictionary<string, object> d = new Dictionary<string, object>();
            d["id"] = c.Id;
            d["look"] = c.Look.ToString();
            d["title"] = c.Title;
            d["detail"] = c.Detail;
            d["source"] = c.Source;
            d["copied"] = c.LastCopied.Ticks.ToString();
            d["pinned"] = c.PinnedAt == null ? "" : c.PinnedAt.Value.Ticks.ToString();
            d["hash"] = c.Hash;
            d["bytes"] = c.Bytes;
            d["imageBytes"] = c.ImageBytes;
            d["thumb"] = c.HasThumb;
            d["icon"] = c.Icon;
            d["several"] = c.Several;
            d["font"] = c.Font ?? "";
            d["bold"] = c.Bold;
            d["italic"] = c.Italic;
            d["name"] = c.Name ?? "";
            d["group"] = c.Group ?? "";
            return d;
        }

        private static Clip Unpack(Dictionary<string, object> d)
        {
            Clip c = new Clip();
            c.Id = (string)d["id"];
            CheckId(c.Id);
            c.Look = (Look)Enum.Parse(typeof(Look), (string)d["look"]);
            c.Tab = Rules.TabOf(c.Look);
            c.Title = (string)d["title"];
            c.Detail = (string)d["detail"];
            c.Source = (string)d["source"];
            c.LastCopied = Time((string)d["copied"]);
            if ((string)d["pinned"] != "") c.PinnedAt = Time((string)d["pinned"]);
            c.Hash = (string)d["hash"];
            c.Bytes = Convert.ToInt64(d["bytes"]);
            c.ImageBytes = Convert.ToInt64(d["imageBytes"]);
            c.HasThumb = (bool)d["thumb"];
            c.Name = Words(d, "name"); // from stage 4 on
            c.Group = Words(d, "group");
            // Lists saved before stage 3 don't have these.
            if (d.ContainsKey("font"))
            {
                if ((string)d["font"] != "") c.Font = (string)d["font"];
                c.Bold = (bool)d["bold"];
                c.Italic = (bool)d["italic"];
            }
            c.Several = d.ContainsKey("several") ? (bool)d["several"] : SeveralFiles.IsMatch(c.Title) && c.Look != Look.Text;
            c.Icon = d.ContainsKey("icon") ? d["icon"] as string : null;
            if (string.IsNullOrEmpty(c.Icon)) c.Icon = c.Several ? "folder" : Rules.IconFor(c.Look, c.Title, new[] { c.Title });
            return c;
        }

        private static string Words(Dictionary<string, object> d, string key)
        {
            object s;
            return d.TryGetValue(key, out s) && (string)s != "" ? (string)s : null;
        }

        private static DateTime Time(string ticks) { return new DateTime(long.Parse(ticks), DateTimeKind.Utc); }

        private static byte[] Read(string path)
        {
            byte[] sealedBytes = null;
            Retry(delegate
            {
                try { sealedBytes = File.ReadAllBytes(path); }
                catch (FileNotFoundException) { }
            });
            return sealedBytes == null ? null : ProtectedData.Unprotect(sealedBytes, null, DataProtectionScope.CurrentUser);
        }

        // Writes beside the old file, then swaps, so losing power leaves either the old or the new one.
        private static void Write(string path, byte[] plain, string keepOldAs)
        {
            byte[] sealedBytes = ProtectedData.Protect(plain, null, DataProtectionScope.CurrentUser);
            string fresh = path + ".new";
            Retry(delegate
            {
                using (FileStream f = new FileStream(fresh, FileMode.Create, FileAccess.Write))
                {
                    f.Write(sealedBytes, 0, sealedBytes.Length);
                    f.Flush(true);
                }
                File.SetCreationTimeUtc(fresh, FileDate);
                File.SetLastWriteTimeUtc(fresh, FileDate);
                if (File.Exists(path)) File.Replace(fresh, path, keepOldAs);
                else File.Move(fresh, path);
            });
        }

        private static void SetAside(string path)
        {
            if (!File.Exists(path)) return;
            string to = path + ".bad";
            for (int n = 2; File.Exists(to); n++) to = path + ".bad" + n;
            File.Move(path, to);
        }

        // Security and backup software can hold a file for a moment.
        internal static void Retry(Action action)
        {
            for (int left = 5; ; left--)
            {
                try { action(); return; }
                catch (Exception ex)
                {
                    if (left <= 1 || !(ex is IOException || ex is UnauthorizedAccessException)) throw;
                }
                Thread.Sleep(50);
            }
        }
    }
}
