// How the panel looks: what's saved, or what's being tried in the settings window. The page asks for it whenever the number
// from Looks changes.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;

namespace ClipboardPanel
{
    public partial class Panel
    {
        private Style trying; // from the settings window, until OK or Cancel
        private int looks = 1;

        private Style Shown { get { return trying ?? settings.Style; } }

        public int Looks() { return looks; }

        // Shows a look on the panel without saving it. Also gives what Automatic text would be, and whether the text is hard to read.
        public string TryLook(string json)
        {
            return Try(delegate
            {
                Style wanted = Wanted(json).Style;
                if (Json(LookOf(wanted)) != Json(LookOf(Shown))) { trying = wanted; looks++; }
                Palette p = ColorsOf(wanted);
                return Json(Map("text", Palette.Hex(p.Automatic), "hard", p.IsHard));
            });
        }

        // Every color by its name in main.css, and the font. "usual" means everything is as it came.
        public string Appearance()
        {
            return Try(delegate
            {
                Palette p = ColorsOf(Shown);
                Style start = new Style();
                string font = ClipFont.Installed(Shown.Font) ?? start.Font;
                return Json(Map("usual", p.Usual && font == start.Font && Shown.FontSize == start.FontSize, "font", font, "fontSize", Shown.FontSize, "clip", Palette.Hex(p.Automatic),
                    "colors", p.All.ToDictionary(c => c.Key, c => Palette.Hex(c.Value))));
            });
        }

        // The panel's pictures in its colors, by name. The page says how tall the search box and the small round buttons are.
        // None means the ones that came with the gadget.
        public string Pictures(int box, int pill)
        {
            return Try(delegate { return Json(Drawing.Pictures(ColorsOf(Shown), Math.Max(20, Math.Min(90, box)), Math.Max(16, Math.Min(90, pill)))); });
        }

        // The installed fonts, A to Z, and whether each one has symbols instead of letters.
        public string Fonts()
        {
            return Try(delegate
            {
                HashSet<string> symbols = ClipFont.Symbols();
                return Json(Map("fonts", ClipFont.Names().Select(n => new object[] { n, symbols.Contains(n) }).ToArray()));
            });
        }

        // Where the mouse is and whether its button is down, for dragging in the settings window.
        public string Mouse()
        {
            try
            {
                Point at = Pointer();
                return at.X + " " + at.Y + " " + (LeftDown() ? 1 : 0);
            }
            catch (Exception) { return "0 0 0"; }
        }

        private Painter Drawing { get { return painter ?? (painter = new Painter(GadgetFolder, walls)); } }

        // A wallpaper's average color depends on how much of it the panel shows, so also on the size.
        private Palette ColorsOf(Style s) { return new Palette(s, walls.Average(s, SizeNow())); }

        private void ForgetTrying()
        {
            bool picture = walls.Forget();
            if (trying == null && !picture) return;
            trying = null;
            looks++;
        }

        private static Dictionary<string, object> LookOf(Style s)
        {
            return Map("background", s.Background, "highlight", s.Highlight, "font", s.Font, "fontSize", s.FontSize, "textColor", s.TextColor,
                "wallpaper", s.Wallpaper, "fit", s.Fit, "dim", s.Dim, "clear", s.Clear, "solidOnHover", s.SolidOnHover);
        }
    }
}
