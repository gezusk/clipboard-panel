// Finds the font, bold and italic of the first visible text in a formatted clip. Nothing in the clip is ever shown as
// HTML, and only the names of installed fonts are given out, so a made-up "font" can't carry anything to the page.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Text;
using System.Globalization;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;

namespace ClipboardPanel
{
    public struct FontLook
    {
        public string Name; // null when it's unknown or not installed
        public bool Bold, Italic;
    }

    public static class ClipFont
    {
        private const int MostBytes = 512 * 1024; // the first visible text is near the start, so this is plenty
        private const int MostDepth = 256;
        private static readonly Lazy<Dictionary<string, string>> Fonts = new Lazy<Dictionary<string, string>>(ReadFonts);

        private static Dictionary<string, string> ReadFonts()
        {
            Dictionary<string, string> d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            using (InstalledFontCollection all = new InstalledFontCollection())
            {
                foreach (FontFamily f in all.Families) { d[f.Name] = f.Name; f.Dispose(); }
            }
            return d;
        }

        // The installed font's own name, or null.
        public static string Installed(string name)
        {
            string found;
            return name != null && Fonts.Value.TryGetValue(name.Trim(), out found) ? found : null;
        }

        public static string[] Names() { return Fonts.Value.Values.OrderBy(n => n, StringComparer.Create(CultureInfo.GetCultureInfo("en-US"), true)).ToArray(); }

        // Fonts with symbols instead of letters, such as Wingdings. Their names can't be read in the font itself.
        public static HashSet<string> Symbols()
        {
            HashSet<string> found = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            LogFont any = new LogFont { Letters = SymbolCharSet, FaceName = "" };
            EachFont add = delegate(ref LogFont f, IntPtr metrics, uint kind, IntPtr data) { found.Add(f.FaceName); return 1; };
            using (Graphics g = Graphics.FromHwnd(IntPtr.Zero))
            {
                IntPtr dc = g.GetHdc();
                try { EnumFontFamiliesEx(dc, ref any, add, IntPtr.Zero, 0); }
                finally { g.ReleaseHdc(dc); }
            }
            return found;
        }

        private const byte SymbolCharSet = 2;
        private delegate int EachFont(ref LogFont font, IntPtr metrics, uint kind, IntPtr data);
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct LogFont
        {
            public int Height, Width, Escapement, Orientation, Weight;
            public byte Italic, Underline, StrikeOut, Letters, OutPrecision, ClipPrecision, Quality, PitchAndFamily;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string FaceName;
        }
        [DllImport("gdi32.dll", CharSet = CharSet.Unicode)] private static extern int EnumFontFamiliesEx(IntPtr dc, ref LogFont font, EachFont each, IntPtr data, uint flags);

        // Reading the list of fonts takes a moment, so it's done ahead of time on the background thread.
        public static bool Ready { get { return Fonts.IsValueCreated; } }
        public static void GetReady() { Installed(""); }

        public static FontLook Read(byte[] rtf, byte[] html)
        {
            FontLook look = new FontLook();
            try { if (rtf != null) look = FromRtf(rtf); }
            catch (Exception) { }
            if (look.Name != null || html == null) return look;
            try
            {
                FontLook other = FromHtml(Encoding.UTF8.GetString(html, 0, Math.Min(html.Length, MostBytes)));
                if (other.Name != null || rtf == null) return other;
            }
            catch (Exception) { }
            return look;
        }

        // ---- RTF: groups in braces, each starting with a copy of the settings around it

        private struct RtfState { public int Font; public bool Bold, Italic, Hidden, Skip, Table; }

        // Groups whose text isn't part of the words copied.
        private static readonly HashSet<string> NotText = new HashSet<string>
        {
            "colortbl", "stylesheet", "info", "pict", "listtext", "pntext", "header", "headerl", "headerr", "headerf",
            "footer", "footerl", "footerr", "footerf", "footnote", "filetbl", "listtable", "listoverridetable", "revtbl"
        };

        private static FontLook FromRtf(byte[] b)
        {
            int end = Math.Min(b.Length, MostBytes), usual = 0, naming = -1;
            Dictionary<int, string> names = new Dictionary<int, string>();
            StringBuilder name = new StringBuilder();
            Stack<RtfState> outer = new Stack<RtfState>();
            RtfState s = new RtfState { Font = -1 };
            for (int i = 0; i < end; )
            {
                char c = (char)b[i++];
                bool visible = false;
                if (c == '{')
                {
                    if (outer.Count == MostDepth) break; // damaged
                    outer.Push(s);
                    continue;
                }
                if (c == '}')
                {
                    if (outer.Count == 0) break;
                    s = outer.Pop();
                    continue;
                }
                if (c == '\\' && i < end)
                {
                    c = (char)b[i++];
                    if (c == '*') { s.Skip = true; continue; }
                    if (c == '\'') { i += 2; visible = true; c = '?'; }
                    else if (!IsLetter(c)) { visible = c == '\\' || c == '{' || c == '}'; }
                    else
                    {
                        int from = i - 1;
                        while (i < end && IsLetter((char)b[i])) i++;
                        string word = Encoding.ASCII.GetString(b, from, i - from);
                        bool minus = i < end && b[i] == '-', has = false;
                        if (minus) i++;
                        long n = 0;
                        while (i < end && b[i] >= '0' && b[i] <= '9') { n = Math.Min(n * 10 + b[i++] - '0', int.MaxValue); has = true; }
                        if (minus) n = -n;
                        if (i < end && b[i] == ' ') i++;
                        bool on = !has || n != 0;
                        switch (word)
                        {
                            case "fonttbl": s.Table = true; break;
                            case "deff": usual = (int)n; break;
                            case "f": if (s.Table) { naming = (int)n; name.Clear(); } else s.Font = (int)n; break;
                            case "b": s.Bold = on; break;
                            case "i": s.Italic = on; break;
                            case "v": s.Hidden = on; break;
                            case "plain": s.Font = -1; s.Bold = s.Italic = s.Hidden = false; break;
                            case "bin": if (n > 0) i = (int)Math.Min(end, i + n); break;
                            case "u": visible = true; break;
                            default: if (NotText.Contains(word)) s.Skip = true; break;
                        }
                        c = '?';
                    }
                }
                else visible = c > ' ';
                if (s.Skip) continue;
                if (s.Table)
                {
                    if (c == ';') { names[naming] = name.ToString(); name.Clear(); }
                    else if (visible || c == ' ') name.Append(c);
                    continue;
                }
                if (!visible || s.Hidden) continue;
                string used;
                names.TryGetValue(s.Font < 0 ? usual : s.Font, out used);
                return new FontLook { Name = Installed(used), Bold = s.Bold, Italic = s.Italic };
            }
            return new FontLook();
        }

        private static bool IsLetter(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'); }

        // ---- HTML: tags, their style attributes, and simple rules from style blocks

        private struct Tag { public string Name; public FontLook Look; }

        private static readonly HashSet<string> Empty = new HashSet<string>
            { "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr" };

        private static FontLook FromHtml(string h)
        {
            // Programs mark where the copied part starts. The tags before it still count, but their text doesn't.
            int start = h.IndexOf("<!--StartFragment", StringComparison.Ordinal);
            int i = Math.Max(0, h.IndexOf('<'));
            Dictionary<string, string> rules = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            List<Tag> open = new List<Tag>();
            FontLook now = new FontLook();
            while (i < h.Length)
            {
                if (h[i] != '<')
                {
                    int stop = h.IndexOf('<', i);
                    if (stop < 0) stop = h.Length;
                    if (stop > start && HasWords(h, i, stop)) return now;
                    i = stop;
                    continue;
                }
                if (string.CompareOrdinal(h, i, "<!--", 0, 4) == 0) { i = After(h, "-->", i + 4); continue; }
                int close = TagEnd(h, i);
                if (close < 0) break;
                int n = i + 1;
                bool closing = n < close && h[n] == '/';
                if (closing) n++;
                int nameEnd = n;
                while (nameEnd < close && !char.IsWhiteSpace(h[nameEnd]) && h[nameEnd] != '/') nameEnd++;
                string tag = h.Substring(n, Math.Min(nameEnd - n, 40)).ToLowerInvariant();
                string inside = h.Substring(nameEnd, close - nameEnd);
                bool alone = close > 0 && h[close - 1] == '/';
                i = close + 1;
                if (tag == "" || tag[0] == '!' || tag[0] == '?') continue;
                if (!closing && (tag == "style" || tag == "script" || tag == "title"))
                {
                    int stop = h.IndexOf("</" + tag, i, StringComparison.OrdinalIgnoreCase);
                    if (stop < 0) break;
                    if (tag == "style") AddRules(rules, h.Substring(i, stop - i));
                    i = stop;
                    continue;
                }
                if (closing)
                {
                    int at = open.Count - 1;
                    while (at >= 0 && open[at].Name != tag) at--;
                    if (at < 0) continue;
                    now = open[at].Look;
                    open.RemoveRange(at, open.Count - at);
                    continue;
                }
                if (alone || Empty.Contains(tag)) continue;
                if (open.Count < MostDepth) open.Add(new Tag { Name = tag, Look = now });
                if (tag == "b" || tag == "strong" || tag == "th" || (tag.Length == 2 && tag[0] == 'h' && char.IsDigit(tag[1]))) now.Bold = true;
                if (tag == "i" || tag == "em") now.Italic = true;
                string value;
                if (tag == "font" && (value = Attribute(inside, "face")) != null) now.Name = FirstInstalled(value) ?? now.Name;
                if (rules.TryGetValue(tag, out value)) Apply(ref now, value);
                foreach (string one in (Attribute(inside, "class") ?? "").Split(new[] { ' ' }, 8, StringSplitOptions.RemoveEmptyEntries))
                {
                    if (rules.TryGetValue("." + one, out value)) Apply(ref now, value);
                    if (rules.TryGetValue(tag + "." + one, out value)) Apply(ref now, value);
                }
                if ((value = Attribute(inside, "style")) != null) Apply(ref now, value);
            }
            return new FontLook();
        }

        private static int After(string h, string what, int from)
        {
            int at = from > h.Length ? -1 : h.IndexOf(what, from, StringComparison.Ordinal);
            return at < 0 ? h.Length : at + what.Length;
        }

        // The ">" that ends a tag, not one inside quotes.
        private static int TagEnd(string h, int from)
        {
            char quote = '\0';
            for (int i = from; i < h.Length; i++)
            {
                char c = h[i];
                if (quote != '\0') { if (c == quote) quote = '\0'; }
                else if (c == '>') return i;
                else if ((c == '"' || c == '\'') && h[i - 1] == '=') quote = c;
            }
            return -1;
        }

        private static bool HasWords(string h, int from, int to)
        {
            for (int i = from; i < to; i++)
            {
                if (char.IsWhiteSpace(h[i])) continue; // including a no-break space
                if (h[i] != '&') return true;
                int end = h.IndexOf(';', i, Math.Min(12, to - i));
                string code = end < 0 ? "" : h.Substring(i, end - i + 1).ToLowerInvariant();
                if (code != "&nbsp;" && code != "&#160;" && code != "&#xa0;") return true;
                i = end;
            }
            return false;
        }

        private static string Attribute(string inside, string name)
        {
            for (int at = 0; (at = inside.IndexOf(name, at, StringComparison.OrdinalIgnoreCase)) >= 0; at += name.Length)
            {
                int i = at + name.Length;
                if (at == 0 || !char.IsWhiteSpace(inside[at - 1])) continue;
                while (i < inside.Length && char.IsWhiteSpace(inside[i])) i++;
                if (i >= inside.Length || inside[i] != '=') continue;
                for (i++; i < inside.Length && char.IsWhiteSpace(inside[i]); ) i++;
                if (i >= inside.Length) return "";
                int end = inside[i] == '"' || inside[i] == '\'' ? inside.IndexOf(inside[i], i + 1) : inside.IndexOfAny(new[] { ' ', '\r', '\n', '\t' }, i);
                if (inside[i] == '"' || inside[i] == '\'') i++;
                if (end < 0) end = inside.Length;
                return inside.Substring(i, end - i).Replace("&quot;", "\"").Replace("&#39;", "'").Replace("&amp;", "&");
            }
            return null;
        }

        // Only rules for a tag, a class, or a tag with a class. The rest can't be matched this simply.
        private static void AddRules(Dictionary<string, string> rules, string css)
        {
            for (int i = 0; i < css.Length; )
            {
                int open = css.IndexOf('{', i), close = open < 0 ? -1 : css.IndexOf('}', open);
                if (close < 0) return;
                string names = css.Substring(i, open - i), body = css.Substring(open + 1, close - open - 1);
                i = close + 1;
                int comment = names.LastIndexOf("*/", StringComparison.Ordinal);
                if (comment >= 0) names = names.Substring(comment + 2);
                if (body.IndexOf("font", StringComparison.OrdinalIgnoreCase) < 0) continue;
                foreach (string one in names.Replace("<!--", "").Split(','))
                {
                    string key = one.Trim(), old;
                    if (key == "" || key.Length > 100 || key[0] == '@' || key.IndexOfAny(new[] { ' ', ':', '>', '#', '[' }) >= 0) continue;
                    if (!rules.TryGetValue(key, out old)) rules[key] = body;
                    else if (old.Length < 4000) rules[key] = old + ";" + body;
                }
            }
        }

        private static void Apply(ref FontLook look, string style)
        {
            foreach (string part in style.Split(';'))
            {
                int colon = part.IndexOf(':');
                if (colon < 0) continue;
                string value = part.Substring(colon + 1).Trim();
                switch (part.Substring(0, colon).Trim().ToLowerInvariant())
                {
                    case "font-family": look.Name = FirstInstalled(value); break;
                    case "font-style": look.Italic = value.StartsWith("italic", StringComparison.OrdinalIgnoreCase) || value.StartsWith("oblique", StringComparison.OrdinalIgnoreCase); break;
                    case "font-weight":
                        int weight;
                        string first = value.Split(' ')[0].ToLowerInvariant();
                        look.Bold = int.TryParse(first, out weight) ? weight >= 600 : first.StartsWith("bold");
                        break;
                }
            }
        }

        private static string FirstInstalled(string list)
        {
            foreach (string one in list.Split(new[] { ',' }, 20))
            {
                string found = Installed(one.Trim().Trim('"', '\''));
                if (found != null) return found;
            }
            return null;
        }
    }
}
