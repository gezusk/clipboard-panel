// Where the panel is, whether it's locked there, and whether it stays on top. Kept in window.json, apart from the other
// settings. There's nothing private in it.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Web.Script.Serialization;

namespace ClipboardPanel
{
    public class Spot
    {
        private const string Name = "window.json";

        public Point? At; // none until the panel has been moved
        public bool Locked, OnTop;

        // Anything missing or damaged is as it was at the very start.
        public static Spot Load(string folder)
        {
            Spot s = new Spot();
            try
            {
                Dictionary<string, object> d = new JavaScriptSerializer().DeserializeObject(File.ReadAllText(Path.Combine(folder, Name))) as Dictionary<string, object>;
                if (d == null) return s;
                object x, y, on;
                if (d.TryGetValue("x", out x) && d.TryGetValue("y", out y) && x is int && y is int) s.At = new Point((int)x, (int)y);
                s.Locked = d.TryGetValue("locked", out on) && on is bool && (bool)on;
                s.OnTop = d.TryGetValue("onTop", out on) && on is bool && (bool)on;
            }
            catch (Exception) { }
            return s;
        }

        // False if it couldn't be saved. The panel still does what was chosen, until it's closed.
        public bool Save(string folder)
        {
            try
            {
                Dictionary<string, object> d = new Dictionary<string, object> { { "locked", Locked }, { "onTop", OnTop } };
                if (At != null)
                {
                    d["x"] = At.Value.X;
                    d["y"] = At.Value.Y;
                }
                string path = Path.Combine(folder, Name), fresh = path + ".new";
                Directory.CreateDirectory(folder);
                File.WriteAllText(fresh, new JavaScriptSerializer().Serialize(d));
                if (File.Exists(path)) File.Replace(fresh, path, null);
                else File.Move(fresh, path);
                return true;
            }
            catch (Exception) { return false; }
        }
    }
}
