// What's being searched for: words, and filters by date, type and program. Decides whether a clip matches.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;

namespace ClipboardPanel
{
    public class Query
    {
        private const string Day = "yyyy-MM-dd";
        private const int NamedTypes = 3, LabelLength = 30;
        private static readonly string[] Spans = { "Today", "Yesterday", "Last 7 days", "Last 30 days" };
        private static readonly Dictionary<string, Kinds> Types = new Dictionary<string, Kinds>
        {
            { "Plain text", Kinds.Plain }, { "Formatted text", Kinds.Formatted }, { "Links", Kinds.Link }, { "Pictures", Kinds.Picture }, { "Audio", Kinds.Audio }, { "Video", Kinds.Video },
            { "Documents", Kinds.Document }, { "Spreadsheets", Kinds.Spreadsheet }, { "PDFs", Kinds.Pdf }, { "Scripts", Kinds.Script }, { "Folders", Kinds.Folder }, { "Other files", Kinds.Other }
        };
        // What people call the common programs. The rest go by their own names.
        private static readonly Dictionary<string, string> Programs = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
        {
            { "chrome", "Chrome" }, { "msedge", "Edge" }, { "firefox", "Firefox" }, { "WINWORD", "Word" }, { "EXCEL", "Excel" }, { "POWERPNT", "PowerPoint" }, { "OUTLOOK", "Outlook" },
            { "olk", "Outlook" }, { "ONENOTE", "OneNote" }, { "ms-teams", "Teams" }, { "Acrobat", "Acrobat" }, { "explorer", "File Explorer" }, { "notepad", "Notepad" }, { "notepad++", "Notepad++" },
            { "Code", "Visual Studio Code" }, { "powershell", "PowerShell" }, { "powershell_ise", "PowerShell ISE" }, { "pwsh", "PowerShell 7" }, { "WindowsTerminal", "Terminal" }, { "cmd", "Command Prompt" },
            { "mstsc", "Remote Desktop" }, { "mmc", "Management Console" }, { "mspaint", "Paint" }, { "SnippingTool", "Snipping Tool" }, { "ScreenClippingHost", "Snipping Tool" }, { "sidebar", "Gadgets" }, { "claude", "Claude" }
        };

        private string[] wanted = new string[0];
        private string span = ""; // one of the named ones
        private DateTime? first, last; // or picked days
        private readonly List<string> types = new List<string>();
        private string program = "";

        // Every word has to be in the clip or its name, in any order.
        public string Words
        {
            get { return string.Join(" ", wanted); }
            set { wanted = (value ?? "").Split((char[])null, StringSplitOptions.RemoveEmptyEntries); }
        }

        public bool Any { get { return wanted.Length > 0 || Filtering; } }
        public bool Filtering { get { return span != "" || first != null || types.Count > 0 || program != ""; } }

        public static string[] TypesIn(Kinds all) { return Types.Where(t => (all & t.Value) != 0).Select(t => t.Key).ToArray(); }
        public Kinds KindsOn { get { return types.Aggregate(Kinds.None, (all, t) => all | Types[t]); } }
        public string[] TypesOn { get { return Types.Keys.Where(types.Contains).ToArray(); } } // always in the same order
        public string Program { get { return program; } }
        public string First { get { return first == null ? "" : first.Value.ToString(Day, CultureInfo.InvariantCulture); } }
        public string Last { get { return last == null ? "" : last.Value.ToString(Day, CultureInfo.InvariantCulture); } }

        // Turns one filter on or off. Several types can be on, but only one date and one program.
        // Picked days are two dates, in either order. Turning off "" turns off the whole kind.
        public void Set(string kind, string value, bool on)
        {
            switch (kind)
            {
                case "date":
                    string named = "";
                    DateTime? from = null, to = null;
                    if (on && Spans.Contains(value)) named = value;
                    else if (on)
                    {
                        DateTime[] days = (value ?? "").Split(' ').Select(ParseDay).OrderBy(d => d).ToArray();
                        if (days.Length != 2) throw new ArgumentException("Unknown date.");
                        from = days[0];
                        to = days[1];
                    }
                    span = named;
                    first = from;
                    last = to;
                    break;
                case "type":
                    if (value == "" && !on) types.Clear();
                    else if (value == null || !Types.ContainsKey(value)) throw new ArgumentException("Unknown type.");
                    else if (!on) types.Remove(value);
                    else if (!types.Contains(value)) types.Add(value);
                    break;
                case "from":
                    program = on ? value ?? "" : "";
                    break;
                default: throw new ArgumentException("Unknown filter.");
            }
        }

        public void ClearFilters()
        {
            Set("date", "", false);
            Set("type", "", false);
            Set("from", "", false);
        }

        // Takes over another query's filters, but not its words.
        public void CopyFilters(Query other)
        {
            span = other.span;
            first = other.first;
            last = other.last;
            program = other.program;
            types.Clear();
            types.AddRange(other.types);
        }

        private static DateTime ParseDay(string s)
        {
            DateTime d;
            if (!DateTime.TryParseExact(s, Day, CultureInfo.InvariantCulture, DateTimeStyles.None, out d)) throw new ArgumentException("Unknown date.");
            return d;
        }

        public static string ProgramName(string source)
        {
            string name;
            if (string.IsNullOrEmpty(source)) return "Unknown";
            return Programs.TryGetValue(source, out name) ? name : source;
        }

        // A clip shown as dots is never found by typing, so searching can't be used to guess a password.
        public bool Matches(Clip c, Index index, DateTime localNow)
        {
            if (wanted.Length > 0 && (c.SecretUntil != null || !wanted.All(w => index.Contains(c.Id, w) || Says(c.Name, w)))) return false;
            return MatchesFilters(c, index, localNow);
        }

        public bool MatchesFilters(Clip c, Index index, DateTime localNow)
        {
            if (types.Count > 0 && !types.Any(t => (index.KindsOf(c.Id) & Types[t]) != 0)) return false;
            if (program != "" && !string.Equals(ProgramName(c.Source), program, StringComparison.OrdinalIgnoreCase)) return false;
            if (span == "" && first == null) return true;
            // Whole days by the clock on the wall, so the hour that's lost or repeated twice a year makes no difference.
            DateTime day = c.LastCopied.ToLocalTime().Date, today = localNow.Date;
            if (first != null) return day >= first && day <= last;
            if (span == "Yesterday") return day == today.AddDays(-1);
            return day <= today && day > today.AddDays(span == "Today" ? -1 : span == "Last 7 days" ? -7 : -30);
        }

        private static bool Says(string name, string word) { return name != null && name.IndexOf(word, StringComparison.OrdinalIgnoreCase) >= 0; }

        public HashSet<string> Find(IEnumerable<Clip> clips, Index index, DateTime localNow)
        {
            return new HashSet<string>(clips.Where(c => Matches(c, index, localNow)).Select(c => c.Id));
        }

        public string DateLabel(DateTime localNow)
        {
            if (first == null) return span;
            return first == last ? DayName(first.Value, localNow) : DayName(first.Value, localNow) + " to " + DayName(last.Value, localNow);
        }

        private static string DayName(DateTime d, DateTime localNow) { return d.ToString(d.Year == localNow.Year ? "MMM d" : "MMM d, yyyy", CultureInfo.InvariantCulture); }

        // Each kind of filter that's on, and the words on its label.
        public List<KeyValuePair<string, string>> Labels(DateTime localNow)
        {
            List<KeyValuePair<string, string>> all = new List<KeyValuePair<string, string>>();
            string date = DateLabel(localNow);
            string[] on = TypesOn;
            if (date != "") all.Add(new KeyValuePair<string, string>("date", date));
            if (on.Length > 0) all.Add(new KeyValuePair<string, string>("type", on.Length <= NamedTypes ? string.Join(", ", on) : string.Join(", ", on.Take(2)) + " and " + (on.Length - 2) + " more"));
            if (program != "") all.Add(new KeyValuePair<string, string>("from", program.Length <= LabelLength ? program : program.Substring(0, LabelLength - 1) + "\u2026"));
            return all;
        }
    }
}
