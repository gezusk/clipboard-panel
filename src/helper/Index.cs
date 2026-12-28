// The words a search looks through, and what types of thing each clip holds. Kept in memory only, and never saved.
using System;
using System.Collections.Generic;
using System.Text;

namespace ClipboardPanel
{
    [Flags]
    public enum Kinds { None = 0, Plain = 1, Formatted = 2, Link = 4, Picture = 8, Audio = 16, Video = 32, Document = 64, Spreadsheet = 128, Pdf = 256, Folder = 512, Other = 1024, Script = 2048 }

    // Not safe for several threads at once. The panel holds its own lock around it.
    public class Index
    {
        private const int TextLength = 10000;       // about four pages
        private const int LocationsLength = 100000; // of all the files in one clip
        private readonly Dictionary<string, string> words = new Dictionary<string, string>();
        private readonly Dictionary<string, Kinds> kinds = new Dictionary<string, Kinds>();

        public bool Ready; // every saved clip has been read
        public int Changes { get; private set; }

        // A clip without contents is known by its title only.
        public void Put(Clip c, Payload p)
        {
            StringBuilder s = new StringBuilder();
            if (!Add(s, p, "text", TextLength)) s.Append(c.Title);
            s.Append('\n');
            Add(s, p, "files", LocationsLength);
            words[c.Id] = s.ToString();
            kinds[c.Id] = Rules.KindsOf(c, p);
            Changes++;
        }

        public bool Has(string id) { return words.ContainsKey(id); }

        public void Remove(string id)
        {
            kinds.Remove(id);
            if (words.Remove(id)) Changes++;
        }

        public Kinds KindsOf(string id)
        {
            Kinds k;
            return kinds.TryGetValue(id, out k) ? k : Kinds.None;
        }

        public bool Contains(string id, string word)
        {
            string s;
            return words.TryGetValue(id, out s) && s.IndexOf(word, StringComparison.OrdinalIgnoreCase) >= 0;
        }

        private static bool Add(StringBuilder s, Payload p, string format, int most)
        {
            byte[] b;
            if (p == null || !p.Formats.TryGetValue(format, out b)) return false;
            s.Append(Encoding.Unicode.GetString(b, 0, Math.Min(b.Length, most * 2)));
            return true;
        }
    }
}
