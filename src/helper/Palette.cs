// Works out every color on the panel from the few the user picks. Each part is known by the color it has in the starting look,
// which is also how main.css names it. The other looks keep the same steps from the background: up toward the text's color
// for things that stand out, and down for the boxes.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;

namespace ClipboardPanel
{
    public class Palette
    {
        private const double Main = 4.5, Lesser = 3; // the least contrast for main text, and for small gray text
        private static readonly Color StartBack = From("#1d252d"), StartHighlight = From("#f2b63c"), NearBlack = From("#1a1300");

        // What main text can lie on: the search box, the filter box, open tab and hovered row, chosen row, and the Keep button.
        private static readonly string[] Surfaces = { "#12181e", "#232d37", "#2a3540", "#33414e", "#26313b", "#2c3742" };
        private static readonly string[] Lines = { "#323d48", "#27313a", "#45525e", "#586675", "#4a5865" };

        public readonly Color Ink; // main text
        public readonly bool Dark, Usual;
        public readonly Dictionary<string, Color> All = new Dictionary<string, Color>(); // by its color in the starting look
        private readonly Color back, highlight, plain; // plain is black or white, whichever is easier to read

        public Palette(Style s) : this(s, From(s.Background)) { }

        // behind: what the panel looks like behind the text, which a wallpaper changes.
        public Palette(Style s, Color behind)
        {
            back = behind;
            highlight = From(s.Highlight);
            plain = Better(back, Color.White, Color.Black);
            Dark = plain.R == 255;
            Ink = s.TextColor == "" ? plain : From(s.TextColor);
            Usual = Same(back, StartBack) && Same(highlight, StartHighlight) && s.TextColor == "";

            All["#1d252d"] = back;
            All["#f2b63c"] = highlight;
            All["#ffffff"] = Ink;
            All["#1a1300"] = Better(highlight, NearBlack, Color.White);
            foreach (string name in Surfaces) All[name] = Surface(name);
            foreach (string name in Lines) All[name] = Step(name, 1);
            bool amber = Same(back, StartBack) && Same(highlight, StartHighlight);
            All["#4a3c17"] = amber ? From("#4a3c17") : Tint(0.25); // a clip that was just copied
            All["#6b511a"] = amber ? From("#6b511a") : Tint(0.42); // matched words, and days between two picked ones

            Color[] on = Surfaces.Concat(new[] { "#1d252d", "#4a3c17", "#6b511a" }).Select(n => All[n]).ToArray();
            bool own = s.TextColor != "";
            All["#9aa8b4"] = Readable(own ? Mix(Ink, back, 0.35) : Step("#9aa8b4", 1), Lesser, on);
            All["#cfd9e1"] = own ? Ink : Readable(Step("#cfd9e1", 1), Main, on);
            All["#6f7d89"] = Readable(Step("#6f7d89", 1), Lesser, back);
            All["#5c6974"] = Step("#5c6974", 1);
            All["#86c5f4"] = Readable(From("#86c5f4"), Main, All["#232d37"], All["#2c3742"]);
            foreach (string name in new[] { "#f0c869", "#8fd6a8" }) All[name] = Readable(From(name), Lesser, All["#2c3742"]);
        }

        // Automatic text, whatever the user picked instead.
        public Color Automatic { get { return plain; } }
        public bool IsHard { get { return Contrast(Ink, back) < Main; } }

        // From 1, the same, to 21, black on white. This is the usual measure for web pages.
        public static double Contrast(Color a, Color b)
        {
            double x = Light(a), y = Light(b);
            return (Math.Max(x, y) + 0.05) / (Math.Min(x, y) + 0.05);
        }
        private static double Light(Color c) { return 0.2126 * Part(c.R) + 0.7152 * Part(c.G) + 0.0722 * Part(c.B); }
        private static double Part(byte v)
        {
            double n = v / 255.0;
            return n <= 0.04045 ? n / 12.92 : Math.Pow((n + 0.055) / 1.055, 2.4);
        }

        public static string Hex(Color c) { return "#" + c.R.ToString("x2") + c.G.ToString("x2") + c.B.ToString("x2"); }
        public static Color From(string hex) { return ColorTranslator.FromHtml(hex); }
        private static bool Same(Color a, Color b) { return a.ToArgb() == b.ToArgb(); }
        private static Color Better(Color on, Color a, Color b) { return Contrast(a, on) >= Contrast(b, on) ? a : b; }

        private static Color Mix(Color a, Color b, double much)
        {
            return Color.FromArgb(Whole(a.R + (b.R - a.R) * much), Whole(a.G + (b.G - a.G) * much), Whole(a.B + (b.B - a.B) * much));
        }
        private static int Whole(double n) { return (int)Math.Max(0, Math.Min(255, Math.Round(n))); }

        // As far from the background as in the starting look. On a light background, the other way.
        private Color Step(string name, int way)
        {
            Color c = From(name);
            int d = Dark ? way : -way;
            return Color.FromArgb(Whole(back.R + d * (c.R - StartBack.R)), Whole(back.G + d * (c.G - StartBack.G)), Whole(back.B + d * (c.B - StartBack.B)));
        }

        // Near mid-gray, a step toward the text's color would make the text hard to read, so it goes the other way.
        private Color Surface(string name)
        {
            Color c = Step(name, 1);
            return Contrast(plain, c) >= Main ? c : Step(name, -1);
        }

        private Color Tint(double much)
        {
            for (; much > 0; much -= 0.02)
            {
                Color c = Mix(back, highlight, much);
                if (Contrast(plain, c) >= Main) return c;
            }
            return back;
        }

        // Moves a color toward black or white until it can be read on all of these.
        private Color Readable(Color c, double least, params Color[] on)
        {
            for (double much = 0; much < 1; much += 0.05)
            {
                Color now = Mix(c, plain, much);
                if (on.All(o => Contrast(now, o) >= least)) return now;
            }
            return plain;
        }
    }
}
