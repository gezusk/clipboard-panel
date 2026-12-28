// Decides what kind of clip something is, and what must not be recorded.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Windows.Forms;

namespace ClipboardPanel
{
    public static class Rules
    {
        private static readonly Dictionary<string, Look> Endings = MakeEndings();
        private static readonly string[] Documents = ".doc .docx .docm .dot .dotx .rtf .odt .txt .md .log .ppt .pptx .pptm .pps .ppsx .odp .pub .gdoc .gslides".Split(' ');
        private static readonly string[] Spreadsheets = ".xls .xlsx .xlsm .xlsb .xlt .xltx .csv .tsv .ods .gsheet".Split(' ');
        private static readonly string[] Scripts = ".ps1 .bat .cmd".Split(' ');
        private static readonly Regex NotSecret = new Regex(
            @"^(https?|ftps?|file)://|^www\.|^[A-Za-z]:[\\/]|^\\\\[^\\]+\\|^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$",
            RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

        private static Dictionary<string, Look> MakeEndings()
        {
            Dictionary<string, Look> d = new Dictionary<string, Look>(StringComparer.OrdinalIgnoreCase);
            foreach (string x in ".jpg .jpeg .png .gif .bmp .webp .tif .tiff .heic".Split(' ')) d[x] = Look.Picture;
            foreach (string x in ".mp3 .wav .m4a .wma .flac .ogg".Split(' ')) d[x] = Look.Audio;
            foreach (string x in ".mp4 .mov .avi .mkv .wmv .webm .m4v".Split(' ')) d[x] = Look.Video;
            return d;
        }

        // Programs such as password managers mark copies that shouldn't be recorded.
        public static bool IsPrivate(IDataObject data)
        {
            if (data.GetDataPresent("ExcludeClipboardContentFromMonitorProcessing", false)) return true;
            if (data.GetDataPresent("Clipboard Viewer Ignore", false)) return true;
            if (!data.GetDataPresent("CanIncludeInClipboardHistory", false)) return false;
            MemoryStream value = data.GetData("CanIncludeInClipboardHistory", false) as MemoryStream;
            byte[] bytes = value == null ? new byte[0] : value.ToArray();
            return bytes.Length >= 4 && BitConverter.ToInt32(bytes, 0) == 0;
        }

        public static bool LooksSecret(string text)
        {
            if (text == null) return false;
            string s = text.Trim();
            if (s.Length < 8 || s.Length > 64 || s.Any(char.IsWhiteSpace)) return false;
            if (!s.Any(char.IsUpper) || !s.Any(char.IsLower) || !s.Any(char.IsDigit) || s.All(char.IsLetterOrDigit)) return false;
            Guid guid;
            return !NotSecret.IsMatch(s) && !Guid.TryParse(s, out guid);
        }

        public static bool IsLink(string text)
        {
            if (text == null) return false;
            string s = text.Trim();
            if (s.Length > 8192 || s.Any(char.IsWhiteSpace)) return false;
            Uri uri;
            return Uri.TryCreate(s, UriKind.Absolute, out uri) && (uri.Scheme == Uri.UriSchemeHttp || uri.Scheme == Uri.UriSchemeHttps);
        }

        // One kind for the whole selection. Different kinds together are Mixed.
        public static Look LookOfFiles(string[] paths)
        {
            Look[] looks = paths.Select(LookOfFile).Distinct().ToArray();
            return looks.Length == 1 ? looks[0] : Look.Mixed;
        }

        private static Look LookOfFile(string path)
        {
            if (Directory.Exists(path)) return Look.Folder;
            Look look;
            return Endings.TryGetValue(Path.GetExtension(path), out look) ? look : Look.File;
        }

        // Which icon a clip gets. Several files share one only when they all have the same ending.
        public static string IconFor(Look look, string text, string[] paths)
        {
            switch (look)
            {
                case Look.Text: return ".txt";
                case Look.Link: return text.TrimStart().StartsWith("https", StringComparison.OrdinalIgnoreCase) ? "https" : "http";
                case Look.Image: return ".png";
                case Look.Folder: case Look.Mixed: return "folder";
            }
            string[] endings = paths.Select(p => Path.GetExtension(p).ToLowerInvariant()).Distinct().ToArray();
            if (endings.Length > 1) return "folder";
            return endings[0].Length < 2 || endings[0].Length > 32 ? "." : endings[0];
        }

        // Every type of thing in a clip, for the filters.
        public static Kinds KindsOf(Clip c, Payload p)
        {
            switch (c.Look)
            {
                case Look.Text: return p != null && (p.Formats.ContainsKey("html") || p.Formats.ContainsKey("rtf")) ? Kinds.Formatted : Kinds.Plain;
                case Look.Link: return Kinds.Link;
                case Look.Image: return Kinds.Picture;
                case Look.Folder: return Kinds.Folder;
            }
            Kinds all = Kinds.None;
            foreach (string path in p == null ? new string[0] : Opener.PathsOf(p)) all |= KindOfFile(path, c.Look == Look.Mixed);
            return all == Kinds.None ? Kinds.Other : all;
        }

        // Goes by the name only, because asking the disk could be slow. In a mixed selection, no ending means a folder.
        private static Kinds KindOfFile(string path, bool mixed)
        {
            string ending = Path.GetExtension(path).ToLowerInvariant();
            Look look;
            if (Endings.TryGetValue(ending, out look)) return look == Look.Picture ? Kinds.Picture : look == Look.Audio ? Kinds.Audio : Kinds.Video;
            if (ending == ".pdf") return Kinds.Pdf;
            if (Documents.Contains(ending)) return Kinds.Document;
            if (Spreadsheets.Contains(ending)) return Kinds.Spreadsheet;
            if (Scripts.Contains(ending)) return Kinds.Script;
            return ending == "" && mixed ? Kinds.Folder : Kinds.Other;
        }

        public static Tab TabOf(Look look)
        {
            switch (look)
            {
                case Look.Text: case Look.Link: return Tab.Text;
                case Look.Image: case Look.Picture: case Look.Audio: case Look.Video: return Tab.Media;
                default: return Tab.Files;
            }
        }
    }
}
