// The pictures behind the panel: three drawn here, and one of the user's own. That one is a small copy, made without the original's
// hidden details, and saved beside the settings only on OK. Until then it's in memory.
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
    public class Wallpaper
    {
        private const string Own = "own", FileName = "wallpaper.png";
        private const int MostWide = 1400, MostTall = 1440, TileWidth = 84, TileHeight = 46;
        private const long MostBytes = 50L * 1024 * 1024, MostPixels = 100L * 1000 * 1000;
        private const int DrawnWidth = 300, DrawnHeight = 560, Sharper = 3; // the built-in ones are drawn at three times this size
        private static readonly string[] BuiltIn = { "dusk", "waves", "wood" };

        private readonly string file;
        private byte[] saved, taken; // the user's picture as on the disk, and one just picked
        private int number;          // goes up with each picture picked
        private string mark;         // the mark of the user's picture, and the number it's for
        private int markedNumber = -1;
        private string openName, sceneKey;
        private Bitmap open, scene;  // the picture and the scene used last
        private Color sceneAverage;

        // The folder the settings are in. Empty means there can't be a picture of the user's own.
        public Wallpaper(string folder)
        {
            file = folder == "" ? "" : Path.Combine(folder, FileName);
            try { if (file != "" && File.Exists(file)) saved = File.ReadAllBytes(file); }
            catch (Exception) { }
            if (saved != null && Get(Own) == null) saved = null;
        }

        public bool IsTrying { get { return taken != null; } }
        public bool HasOwn { get { return (taken ?? saved) != null; } }

        // A picture by name, or null if there's none. It's kept for the next time, so don't dispose of it.
        public Bitmap Get(string name)
        {
            string key = name + (name == Own ? number : 0);
            if (open != null && openName == key) return open;
            Bitmap b = null;
            try
            {
                if (name == Own && HasOwn) b = Open(taken ?? saved);
                else if (BuiltIn.Contains(name)) b = Drawn(name);
            }
            catch (Exception) { }
            if (b == null) return null;
            if (open != null) open.Dispose();
            open = b;
            openName = key;
            return b;
        }

        // Tells one picture from another in the names of the backgrounds made with it.
        public string Mark(string name)
        {
            if (name != Own || !HasOwn) return name;
            if (markedNumber == number) return mark;
            uint sum = 2166136261;
            foreach (byte b in taken ?? saved) sum = unchecked((sum ^ b) * 16777619);
            markedNumber = number;
            return mark = name + sum.ToString("x8");
        }

        // ---- The user's own picture
        // Makes a small copy of the picture to try. False if it can't be used, and then nothing changes.
        public bool Take(string path)
        {
            try
            {
                using (FileStream from = File.OpenRead(path))
                {
                    if (from.Length > MostBytes) return false;
                    using (Image size = Image.FromStream(from, false, false)) // reads only the start of the file
                    {
                        if ((long)size.Width * size.Height > MostPixels) return false;
                        if (!new[] { ImageFormat.Jpeg, ImageFormat.Png, ImageFormat.Bmp }.Contains(size.RawFormat)) return false;
                    }
                    from.Position = 0;
                    using (Image i = Image.FromStream(from, false, true))
                    using (Bitmap small = Smaller(i))
                    using (MemoryStream m = new MemoryStream())
                    {
                        small.Save(m, ImageFormat.Png);
                        taken = m.ToArray();
                        number++;
                    }
                }
                return true;
            }
            catch (Exception) { return false; } // GDI+ says "out of memory" for a file that isn't a picture
        }

        // OK. Gives what was there before, for PutBack.
        public byte[] Keep()
        {
            byte[] before = saved;
            if (taken == null) return before;
            Write(taken);
            saved = taken;
            taken = null;
            return before;
        }

        public void PutBack(byte[] before)
        {
            taken = null;
            number++;
            saved = before;
            try
            {
                if (before != null) Write(before);
                else File.Delete(file);
            }
            catch (Exception) { }
        }

        // Cancel. True if there was one.
        public bool Forget()
        {
            if (taken == null) return false;
            taken = null;
            number++;
            return true;
        }

        // The old picture stays until the new one is all there.
        private void Write(byte[] all)
        {
            string next = file + ".new";
            File.WriteAllBytes(next, all);
            if (File.Exists(file)) File.Replace(next, file, null);
            else File.Move(next, file);
        }

        private static Bitmap Open(byte[] all)
        {
            using (MemoryStream m = new MemoryStream(all))
            using (Image i = Image.FromStream(m, false, true))
                return Copy(i, i.Width, i.Height);
        }

        // Phones save photos sideways, with a note of which way is up.
        private static Bitmap Smaller(Image i)
        {
            RotateFlipType turn = Turn(i);
            bool sideways = turn == RotateFlipType.Rotate90FlipNone || turn == RotateFlipType.Rotate270FlipNone || turn == RotateFlipType.Rotate90FlipX || turn == RotateFlipType.Rotate270FlipX;
            double much = Math.Min(1, Math.Min((double)(sideways ? MostTall : MostWide) / i.Width, (double)(sideways ? MostWide : MostTall) / i.Height));
            Bitmap b = Copy(i, Math.Max(1, (int)Math.Round(i.Width * much)), Math.Max(1, (int)Math.Round(i.Height * much)));
            b.RotateFlip(turn);
            return b;
        }

        private static RotateFlipType Turn(Image i)
        {
            const int WayUp = 0x0112;
            if (!i.PropertyIdList.Contains(WayUp)) return RotateFlipType.RotateNoneFlipNone;
            byte[] v = i.GetPropertyItem(WayUp).Value;
            switch (v != null && v.Length > 0 ? v[0] : 0)
            {
                case 2: return RotateFlipType.RotateNoneFlipX;
                case 3: return RotateFlipType.Rotate180FlipNone;
                case 4: return RotateFlipType.Rotate180FlipX;
                case 5: return RotateFlipType.Rotate90FlipX;
                case 6: return RotateFlipType.Rotate90FlipNone;
                case 7: return RotateFlipType.Rotate270FlipX;
                case 8: return RotateFlipType.Rotate270FlipNone;
                default: return RotateFlipType.RotateNoneFlipNone;
            }
        }

        private static Bitmap Copy(Image i, int width, int height)
        {
            Bitmap b = new Bitmap(width, height, PixelFormat.Format32bppArgb);
            using (Graphics g = Graphics.FromImage(b)) Place(g, i, new RectangleF(0, 0, width, height));
            return b;
        }

        // Edges are drawn as if the picture went on, so they don't fade.
        private static void Place(Graphics g, Image i, RectangleF to)
        {
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = PixelOffsetMode.Half;
            using (ImageAttributes how = new ImageAttributes())
            {
                how.SetWrapMode(WrapMode.TileFlipXY);
                g.DrawImage(i, new[] { to.Location, new PointF(to.Right, to.Top), new PointF(to.Left, to.Bottom) }, new RectangleF(0, 0, i.Width, i.Height), GraphicsUnit.Pixel, how);
            }
        }

        // ---- On the panel
        // The background color with the picture on it, before any dimming. Null if there's no picture. Kept, like Get.
        public Bitmap Scene(Style s, Size size)
        {
            string key = s.Wallpaper + (s.Wallpaper == Own ? number : 0) + s.Fit + s.Background + size;
            if (scene != null && key == sceneKey) return scene;
            Bitmap picture = Get(s.Wallpaper);
            if (picture == null) return null;
            Bitmap b = new Bitmap(size.Width, size.Height, PixelFormat.Format32bppArgb);
            using (Graphics g = Graphics.FromImage(b))
            {
                g.Clear(ColorTranslator.FromHtml(s.Background));
                float w = picture.Width, h = picture.Height;
                if (s.Fit == "tile")
                {
                    if (s.Wallpaper != Own) { w /= Sharper; h /= Sharper; }
                    for (float y = 0; y < size.Height; y += h) for (float x = 0; x < size.Width; x += w) Place(g, picture, new RectangleF(x, y, w, h));
                }
                else
                {
                    float across = size.Width / w, down = size.Height / h, much = s.Fit == "fit" ? Math.Min(across, down) : Math.Max(across, down);
                    w *= much;
                    h *= much;
                    Place(g, picture, new RectangleF((size.Width - w) / 2, (size.Height - h) / 2, w, h));
                }
            }
            if (scene != null) scene.Dispose();
            scene = b;
            sceneKey = key;
            sceneAverage = AverageOf(b);
            return b;
        }

        // What text lies on: the average color of what's behind it, after dimming.
        public Color Average(Style s, Size size)
        {
            Color back = ColorTranslator.FromHtml(s.Background);
            if (s.Dim == 100 || Scene(s, size) == null) return back;
            return Color.FromArgb(Dimmed(sceneAverage.R, back.R, s.Dim), Dimmed(sceneAverage.G, back.G, s.Dim), Dimmed(sceneAverage.B, back.B, s.Dim));
        }
        private static int Dimmed(int from, int to, int dim) { return (int)Math.Round(from + (to - from) * dim / 100.0); }

        private static Color AverageOf(Bitmap b)
        {
            BitmapData d = b.LockBits(new Rectangle(Point.Empty, b.Size), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            byte[] all = new byte[d.Stride * b.Height];
            try { Marshal.Copy(d.Scan0, all, 0, all.Length); }
            finally { b.UnlockBits(d); }
            long red = 0, green = 0, blue = 0, count = all.Length / 4;
            for (int i = 0; i < all.Length; i += 4) { blue += all[i]; green += all[i + 1]; red += all[i + 2]; }
            return Color.FromArgb((int)(red / count), (int)(green / count), (int)(blue / count));
        }

        // ---- The settings window
        // A small one of each, by name, as addresses the page can use.
        public Dictionary<string, string> Tiles()
        {
            Dictionary<string, string> all = new Dictionary<string, string>();
            foreach (string name in BuiltIn.Concat(new[] { Own }))
            {
                Bitmap b = Get(name);
                if (b == null) continue;
                using (Bitmap tile = new Bitmap(TileWidth, TileHeight, PixelFormat.Format32bppArgb))
                using (Graphics g = Graphics.FromImage(tile))
                {
                    float much = Math.Max((float)TileWidth / b.Width, (float)TileHeight / b.Height), w = b.Width * much, h = b.Height * much;
                    Place(g, b, new RectangleF((TileWidth - w) / 2, (TileHeight - h) / 2, w, h));
                    all[name] = Painter.Address(tile);
                }
            }
            return all;
        }

        // ---- The three that come with it, as in the mockup
        private static Bitmap Drawn(string name)
        {
            Bitmap b = new Bitmap(DrawnWidth * Sharper, DrawnHeight * Sharper, PixelFormat.Format32bppArgb);
            using (Graphics g = Graphics.FromImage(b))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.PixelOffsetMode = PixelOffsetMode.Half;
                g.ScaleTransform(Sharper, Sharper);
                if (name == "dusk") Dusk(g);
                if (name == "waves") Waves(g);
                if (name == "wood") Wood(g);
            }
            return b;
        }

        private static void Dusk(Graphics g)
        {
            RectangleF all = new RectangleF(0, 0, DrawnWidth, DrawnHeight);
            using (LinearGradientBrush sky = new LinearGradientBrush(new RectangleF(0, -1, DrawnWidth, DrawnHeight + 2), Color.Black, Color.White, LinearGradientMode.Vertical))
            {
                sky.InterpolationColors = new ColorBlend { Colors = new[] { Palette.From("#33497c"), Palette.From("#c9738a"), Palette.From("#f3b27a") }, Positions = new[] { 0f, 0.6f, 1f } };
                g.FillRectangle(sky, all);
            }
            using (Brush moon = new SolidBrush(Palette.From("#ffe2a8"))) g.FillEllipse(moon, 171, 266, 68, 68);
            using (Brush far = new SolidBrush(Palette.From("#4b4a76")))
                g.FillPolygon(far, new[] { new PointF(-1, 381), new PointF(90, 290), new PointF(160, 360), new PointF(230, 270), new PointF(301, 351), new PointF(301, 561), new PointF(-1, 561) });
            Hill(g, "#27304f", 450, 400, 480, 430);
        }

        private static void Waves(Graphics g)
        {
            using (Brush sea = new SolidBrush(Palette.From("#164a5b"))) g.FillRectangle(sea, 0, 0, DrawnWidth, DrawnHeight);
            Hill(g, "#1f6a78", 235, 105, 365, 190);
            Hill(g, "#2c8c90", 340, 215, 440, 300);
        }

        // A curve from one side to the other, filled down to the bottom.
        private static void Hill(Graphics g, string color, float left, float first, float second, float right)
        {
            using (Brush fill = new SolidBrush(Palette.From(color)))
            using (GraphicsPath p = new GraphicsPath())
            {
                p.AddBezier(-1, left, DrawnWidth * 0.3f, first, DrawnWidth * 0.63f, second, DrawnWidth + 1, right);
                p.AddLine(DrawnWidth + 1, DrawnHeight + 1, -1, DrawnHeight + 1);
                p.CloseFigure();
                g.FillPath(fill, p);
            }
        }

        private static void Wood(Graphics g)
        {
            const int Plank = 40;
            int[] joints = { 95, 205, 140, 180, 110, 215, 155 };
            using (Brush board = new SolidBrush(Palette.From("#7a5232"))) g.FillRectangle(board, 0, 0, DrawnWidth, DrawnHeight);
            using (Pen gap = new Pen(Palette.From("#55361f"), 2))
                for (int i = 0; i * Plank < DrawnHeight; i++)
                {
                    g.DrawLine(gap, 0, (i + 1) * Plank, DrawnWidth, (i + 1) * Plank);
                    g.DrawLine(gap, joints[i % joints.Length], i * Plank, joints[i % joints.Length], (i + 1) * Plank);
                }
        }
    }
}
