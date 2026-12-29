// Draws the panel's background at any size, and its small pictures in any colors. The backgrounds go in the
// page's own folder. They hold no clips, and each gets a name of its own so an older one isn't shown in its place.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;

namespace ClipboardPanel
{
    public class Painter
    {
        private const string Folder = "look", Usual = "images/panel.png"; // Usual is 280 by 1000 and comes with the panel
        private const int Round = 10;
        private readonly string page;
        private readonly Wallpaper walls;
        private string last;

        // An empty folder means pictures can't be drawn, and the usual one is stretched instead.
        public Painter(string pageFolder, Wallpaper wallpaper) { page = pageFolder; walls = wallpaper; }

        // The picture's address on the page.
        public string Background(Style s, Size size)
        {
            bool bare = s.Dim == 100 || walls.Get(s.Wallpaper) == null; // only the background color
            bool usual = bare && size.Width == Settings.UsualWidth && size.Height == Settings.UsualHeight && s.Background == new Style().Background;
            if (usual || string.IsNullOrEmpty(page)) return Usual;
            string name = "panel-" + size.Width + "x" + size.Height + "-" + s.Background.Substring(1) + (bare ? "" : "-" + walls.Mark(s.Wallpaper) + "-" + s.Fit + "-" + s.Dim) + ".png";
            if (name == last) return Folder + "/" + name;
            try
            {
                string folder = Path.Combine(page, Folder), path = Path.Combine(folder, name);
                Directory.CreateDirectory(folder);
                using (MemoryStream m = new MemoryStream())
                {
                    using (Bitmap b = Draw(s, size, false)) b.Save(m, ImageFormat.Png);
                    File.WriteAllBytes(path, m.ToArray());
                }
                foreach (string old in Directory.GetFiles(folder, "panel-*.png").Where(f => Path.GetFileName(f) != name && Path.GetFileName(f) != last))
                {
                    try { File.Delete(old); } // the one before this may still be on screen, so it's left for next time
                    catch (Exception) { }
                }
                last = name;
                return Folder + "/" + name;
            }
            catch (Exception) { return Usual; }
        }

        // The panel with nothing on it. While it's solid, Windows rounds the window's corners itself, so the page's own background is
        // square. The see-through picture has to have its rounded corners in it.
        public Bitmap Draw(Style s, Size size, bool rounded)
        {
            Bitmap b = new Bitmap(size.Width, size.Height, PixelFormat.Format32bppArgb);
            using (Graphics g = Graphics.FromImage(b))
            using (Bitmap picture = Dimmed(s, size))
            using (Brush fill = picture == null ? (Brush)new SolidBrush(ColorTranslator.FromHtml(s.Background)) : new TextureBrush(picture))
            using (Pen edge = new Pen(Edge(s, size)))
            {
                if (!rounded)
                {
                    g.FillRectangle(fill, 0, 0, size.Width, size.Height);
                    g.DrawRectangle(edge, 0, 0, size.Width - 1, size.Height - 1);
                    return b;
                }
                g.SmoothingMode = SmoothingMode.AntiAlias;
                using (GraphicsPath shape = Rounded(0.5f, 0.5f, size.Width - 1, size.Height - 1, Round))
                {
                    g.FillPath(fill, shape);
                    g.DrawPath(edge, shape);
                }
            }
            return b;
        }

        public Color Edge(Style s, Size size)
        {
            Color back = walls.Average(s, size);
            return Darker(back, new Palette(s, back).Dark ? 45 : 75);
        }

        private Bitmap Dimmed(Style s, Size size)
        {
            Bitmap scene = s.Dim == 100 ? null : walls.Scene(s, size);
            if (scene == null) return null;
            Bitmap b = new Bitmap(scene);
            using (Graphics g = Graphics.FromImage(b))
            using (Brush over = new SolidBrush(Color.FromArgb((int)Math.Round(s.Dim * 2.55), ColorTranslator.FromHtml(s.Background)))) g.FillRectangle(over, 0, 0, size.Width, size.Height);
            return b;
        }

        private static Color Darker(Color c, int percent) { return Color.FromArgb(c.R * percent / 100, c.G * percent / 100, c.B * percent / 100); }

        // ---- The small pictures
        // They come with the panel in the starting colors. Here each is its name, then what it's filled with and what's drawn on
        // it, or only what's drawn.
        public static readonly string[] Recolored =
        {
            "tab-text #9aa8b4", "tab-media #9aa8b4", "tab-files #9aa8b4", "tab-pinned #9aa8b4", "tab-text-on #f2b63c", "tab-media-on #f2b63c", "tab-files-on #f2b63c", "tab-pinned-on #f2b63c",
            "clip-text #2c3742 #cfd9e1", "clip-media #2c3742 #cfd9e1", "clip-files #2c3742 #f0c869", "clip-web #2c3742 #86c5f4", "clip-play #2c3742 #8fd6a8", "clip-tile #2c3742", "clip-lock #9aa8b4",
            "pause #1d252d #9aa8b4", "resume #f2b63c #1a1300", "clear #12181e #cfd9e1", "funnel #12181e #9aa8b4", "funnel-on #12181e #f2b63c",
            "open #232d37 #cfd9e1", "closed #232d37 #cfd9e1", "off #f2b63c #1a1300", "grip #9aa8b4", "badge #f2b63c", "badge-none #4a5865"
        };
        private const int Faint = 3; // how solid the parts are that only catch presses

        // The pictures as addresses the page can use, by name. The search box and pills are drawn as tall as the font needs.
        // None at all means the ones that came with the panel.
        public Dictionary<string, string> Pictures(Palette p, int box, int pill)
        {
            Dictionary<string, string> all = new Dictionary<string, string>();
            if (p.Usual && box == UsualBox && pill == UsualPill || string.IsNullOrEmpty(page)) return all;
            try
            {
                foreach (string one in Recolored)
                {
                    string[] parts = one.Split(' ');
                    using (Bitmap from = new Bitmap(Path.Combine(page, "images", parts[0] + ".png")))
                    using (Bitmap b = from.Clone(new Rectangle(Point.Empty, from.Size), PixelFormat.Format32bppArgb))
                    {
                        Color fill = Palette.From(parts[1]), line = Palette.From(parts[parts.Length - 1]);
                        Recolor(b, fill, line, p.All[parts[1]], p.All[parts[parts.Length - 1]]);
                        all[parts[0]] = Address(b);
                    }
                }
                all["search"] = Box(p, box, "#323d48", "#9aa8b4");
                all["search-on"] = Box(p, box, "#f2b63c", "#cfd9e1");
                all["pill"] = Pill(p, pill, "#232d37", "#586675");
                all["pill-on"] = Pill(p, pill, "#f2b63c", "#f2b63c");
                return all;
            }
            catch (Exception) { return new Dictionary<string, string>(); }
        }
        private const int UsualBox = 30, UsualPill = 24, BoxWidth = 643, PillWidth = 270; // wide enough for the widest panel

        // Smooth edges are part one color and part the other, so each pixel gets the same share of the new ones.
        private static void Recolor(Bitmap b, Color fill, Color line, Color newFill, Color newLine)
        {
            BitmapData d = b.LockBits(new Rectangle(Point.Empty, b.Size), ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
            try
            {
                byte[] all = new byte[d.Stride * b.Height];
                Marshal.Copy(d.Scan0, all, 0, all.Length);
                int r = line.R - fill.R, g = line.G - fill.G, u = line.B - fill.B, length = r * r + g * g + u * u;
                for (int i = 0; i < all.Length; i += 4)
                {
                    if (all[i + 3] <= Faint) continue;
                    double much = length == 0 ? 0 : (double)((all[i + 2] - fill.R) * r + (all[i + 1] - fill.G) * g + (all[i] - fill.B) * u) / length;
                    much = Math.Max(0, Math.Min(1, much));
                    all[i + 2] = (byte)Math.Round(newFill.R + (newLine.R - newFill.R) * much);
                    all[i + 1] = (byte)Math.Round(newFill.G + (newLine.G - newFill.G) * much);
                    all[i] = (byte)Math.Round(newFill.B + (newLine.B - newFill.B) * much);
                }
                Marshal.Copy(all, 0, d.Scan0, all.Length);
            }
            finally { b.UnlockBits(d); }
        }

        private static string Box(Palette p, int height, string edge, string line)
        {
            using (Bitmap b = new Bitmap(BoxWidth, height, PixelFormat.Format32bppArgb))
            using (Graphics g = Graphics.FromImage(b))
            using (GraphicsPath shape = Rounded(0.5f, 0.5f, BoxWidth - 1, height - 1, 8))
            using (Brush fill = new SolidBrush(p.All["#12181e"]))
            using (Pen around = new Pen(p.All[edge]), glass = new Pen(p.All[line], 2.2f))
            {
                g.Clear(Color.FromArgb(Faint, 255, 255, 255));
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.FillPath(fill, shape);
                g.DrawPath(around, shape);
                g.TranslateTransform(9, (height - 14) / 2);
                g.ScaleTransform(14f / 24, 14f / 24);
                g.DrawEllipse(glass, 4, 4, 11, 11);
                g.DrawLine(glass, 13.5f, 13.5f, 19.5f, 19.5f);
                return Address(b);
            }
        }

        private static string Pill(Palette p, int height, string inside, string edge)
        {
            using (Bitmap b = new Bitmap(PillWidth, height, PixelFormat.Format32bppArgb))
            using (Graphics g = Graphics.FromImage(b))
            using (GraphicsPath shape = Rounded(0.5f, 0.5f, PillWidth - 1, height - 1, Math.Min(22, height - 2)))
            using (Brush fill = new SolidBrush(p.All[inside]))
            using (Pen around = new Pen(p.All[edge]))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.FillPath(fill, shape);
                g.DrawPath(around, shape);
                return Address(b);
            }
        }

        public static string Address(Bitmap b)
        {
            using (MemoryStream m = new MemoryStream())
            {
                b.Save(m, ImageFormat.Png);
                return "data:image/png;base64," + Convert.ToBase64String(m.ToArray());
            }
        }

        private static GraphicsPath Rounded(float x, float y, float w, float h, float d)
        {
            GraphicsPath p = new GraphicsPath();
            p.AddArc(x, y, d, d, 180, 90);
            p.AddArc(x + w - d, y, d, d, 270, 90);
            p.AddArc(x + w - d, y + h - d, d, d, 0, 90);
            p.AddArc(x, y + h - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }
    }
}
