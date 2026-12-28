// What the user has chosen in the settings window. Every value is checked here, whether it comes from the window or the file,
// so the rest of the helper never sees one that's out of range.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace ClipboardPanel
{
    // How the panel looks. The colors that follow from it are worked out in Palette, and the sizes by the page.
    public class Style
    {
        public string Background = "#1D252D", Highlight = "#F2B63C", Font = "Segoe UI";
        public string TextColor = "";  // "" is automatic: black or white
        public string Wallpaper = "", Fit = "fill";
        public int FontSize = 10, Dim = 60, Clear = 0;
        public bool SolidOnHover = true;
    }

    public class Settings
    {
        public const int Never = 0, LeastClips = 10, MostClipsAllowed = 2000, LeastMb = 10, MostMb = 2000, MostDays = 365;
        public const int LeastWidth = 220, MostWidth = 700, LeastHeight = 300, UsualWidth = 280, UsualHeight = 1000;
        private const int FileVersion = 1, MostHeight = 20000; // the screen sets the real limit on height
        private static readonly Regex Color = new Regex(@"^#[0-9A-Fa-f]{6}\z"), FontName = new Regex(@"^[^""\p{C}]{1,64}\z");
        private static readonly string[] Wallpapers = { "", "dusk", "waves", "wood", "own" }, Fits = { "fill", "fit", "tile" };

        public int ClearDays = 30, MostClips = 500, ImageMb = 200; // ClearDays can be Never
        public bool ShortcutOn = true;
        public string Shortcut = "Ctrl + `";
        public int Width = UsualWidth, Height = UsualHeight;
        public Style Style = new Style();

        public static Settings Read(string json) { return Read(json, new Settings()); }

        // Values that are missing or make no sense stay as they are in "now". Numbers out of range go to the nearest limit.
        public static Settings Read(string json, Settings now)
        {
            Dictionary<string, object> d = Parse(json), l;
            if (d == null) throw new InvalidDataException("These aren't settings.");
            Settings s = new Settings();
            s.ClearDays = Number(d, "clearDays", now.ClearDays, 1, MostDays, true);
            s.MostClips = Number(d, "mostClips", now.MostClips, LeastClips, MostClipsAllowed, false);
            s.ImageMb = Number(d, "imageMb", now.ImageMb, LeastMb, MostMb, false);
            s.ShortcutOn = Flag(d, "shortcutOn", now.ShortcutOn);
            s.Shortcut = Text(d, "shortcut", now.Shortcut, Hotkey.IsAllowed);
            s.Width = Number(d, "width", now.Width, LeastWidth, MostWidth, false);
            s.Height = Number(d, "height", now.Height, LeastHeight, MostHeight, false);
            object inner;
            l = (d.TryGetValue("style", out inner) ? inner as Dictionary<string, object> : null) ?? new Dictionary<string, object>();
            Style was = now.Style;
            s.Style.Background = Text(l, "background", was.Background, Color.IsMatch).ToUpperInvariant();
            s.Style.Highlight = Text(l, "highlight", was.Highlight, Color.IsMatch).ToUpperInvariant();
            s.Style.Font = Text(l, "font", was.Font, FontName.IsMatch);
            s.Style.TextColor = Text(l, "textColor", was.TextColor, c => c == "" || Color.IsMatch(c)).ToUpperInvariant();
            s.Style.Wallpaper = Text(l, "wallpaper", was.Wallpaper, Wallpapers.Contains);
            s.Style.Fit = Text(l, "fit", was.Fit, Fits.Contains);
            s.Style.FontSize = Number(l, "fontSize", was.FontSize, 8, 20, false);
            s.Style.Dim = Number(l, "dim", was.Dim, 0, 100, false);
            s.Style.Clear = Number(l, "clear", was.Clear, 0, 90, false);
            s.Style.SolidOnHover = Flag(l, "solidOnHover", was.SolidOnHover);
            return s;
        }

        public string Write()
        {
            Dictionary<string, object> l = new Dictionary<string, object>
            {
                { "background", Style.Background }, { "highlight", Style.Highlight }, { "font", Style.Font }, { "fontSize", Style.FontSize }, { "textColor", Style.TextColor },
                { "wallpaper", Style.Wallpaper }, { "fit", Style.Fit }, { "dim", Style.Dim }, { "clear", Style.Clear }, { "solidOnHover", Style.SolidOnHover }
            };
            return new JavaScriptSerializer().Serialize(new Dictionary<string, object>
            {
                { "version", FileVersion }, { "clearDays", ClearDays }, { "mostClips", MostClips }, { "imageMb", ImageMb }, { "shortcutOn", ShortcutOn }, { "shortcut", Shortcut },
                { "width", Width }, { "height", Height }, { "style", l }
            });
        }

        // Whether a saved file can be believed. The three numbers that decide what's deleted must be there and in range,
        // because guessing at one could delete clips.
        public static bool IsSound(string json)
        {
            Dictionary<string, object> d = Parse(json);
            return d != null && IsWhole(d, "version", FileVersion, FileVersion) && IsWhole(d, "clearDays", Never, MostDays)
                && IsWhole(d, "mostClips", LeastClips, MostClipsAllowed) && IsWhole(d, "imageMb", LeastMb, MostMb);
        }

        private static Dictionary<string, object> Parse(string json)
        {
            try { return new JavaScriptSerializer().DeserializeObject(json) as Dictionary<string, object>; }
            catch (Exception) { return null; }
        }

        private static bool IsWhole(Dictionary<string, object> d, string key, int least, int most)
        {
            object o;
            return d.TryGetValue(key, out o) && o is int && (int)o >= least && (int)o <= most;
        }

        private static int Number(Dictionary<string, object> d, string key, int now, int least, int most, bool orNever)
        {
            object o;
            if (!d.TryGetValue(key, out o) || !(o is int || o is long || o is decimal || o is double)) return now;
            double n = Convert.ToDouble(o);
            if (double.IsNaN(n)) return now;
            if (orNever && n == Never) return Never;
            return (int)Math.Max(least, Math.Min(most, n));
        }

        private static bool Flag(Dictionary<string, object> d, string key, bool now)
        {
            object o;
            return d.TryGetValue(key, out o) && o is bool ? (bool)o : now;
        }

        private static string Text(Dictionary<string, object> d, string key, string now, Func<string, bool> allowed)
        {
            object o;
            string s = d.TryGetValue(key, out o) ? o as string : null;
            return s != null && allowed(s) ? s : now;
        }
    }
}
