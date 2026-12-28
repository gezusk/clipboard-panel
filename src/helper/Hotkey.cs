// The one shortcut that works in every program, Ctrl + ` to start with. Windows says when it's pressed, so nothing else typed is ever seen.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace ClipboardPanel
{
    public class Hotkey : NativeWindow
    {
        private const int WmHotkey = 0x0312, Id = 1, TryId = 2;
        private const uint Alt = 0x1, Ctrl = 0x2, Shift = 0x4, OnlyOnce = 0x4000; // OnlyOnce: holding it down counts as one press
        private const string With = " + ";
        private static readonly Dictionary<int, string> Names = MakeNames();
        // Taking one of these from every other program would be a mistake that's hard to see.
        private static readonly string[] Needed = { "Ctrl + A", "Ctrl + C", "Ctrl + S", "Ctrl + V", "Ctrl + X", "Ctrl + Y", "Ctrl + Z", "Alt + F4" };

        // Tests replace these: window, number, modifier keys, key.
        public Func<IntPtr, int, uint, uint, bool> Register = RegisterHotKey;
        public Action<IntPtr, int> Unregister = (w, id) => UnregisterHotKey(w, id);

        private Action pressed;
        private string held; // the shortcut Windows is holding for the panel, or null

        // False when another program already uses the shortcut.
        public bool Start(Action onPressed, string keys, bool on)
        {
            pressed = onPressed;
            CreateHandle(new CreateParams { Parent = new IntPtr(-3) }); // HWND_MESSAGE
            return !on || Take(keys, Id);
        }

        public void Stop()
        {
            if (Handle == IntPtr.Zero) return;
            LetGo();
            DestroyHandle();
        }

        // Lets go of the old shortcut and takes the new one. If the new one is taken, the old one stays and this is false.
        public bool Change(string keys, bool on)
        {
            string old = held;
            if (on && keys == old) return true;
            LetGo();
            if (!on || Take(keys, Id)) return true;
            if (old != null) Take(old, Id);
            return false;
        }

        public void LetGo()
        {
            if (held != null) Unregister(Handle, Id);
            held = null;
        }

        // Whether it could be taken now. It isn't kept.
        public bool IsFree(string keys)
        {
            if (keys == held) return true;
            uint mods, key;
            if (!Parse(keys, out mods, out key) || !Register(Handle, TryId, mods | OnlyOnce, key)) return false;
            Unregister(Handle, TryId);
            return true;
        }

        private bool Take(string keys, int id)
        {
            uint mods, key;
            if (!Parse(keys, out mods, out key) || !Register(Handle, id, mods | OnlyOnce, key)) return false;
            held = keys;
            return true;
        }

        // ---- Names, such as Ctrl + Shift + K

        // Why this can't be the shortcut, or "" when it can.
        public static string WhyNot(string keys)
        {
            uint mods, key;
            if (!Parse(keys, out mods, out key)) return "Use Ctrl or Alt with another key";
            return Needed.Contains(keys) ? keys + " is needed in other programs" : "";
        }

        public static bool IsAllowed(string keys) { return WhyNot(keys) == ""; }

        // "" for a key that has no name here.
        public static string Name(int key, bool ctrl, bool alt, bool shift)
        {
            string name;
            if (!Names.TryGetValue(key, out name)) return "";
            return (ctrl ? "Ctrl" + With : "") + (alt ? "Alt" + With : "") + (shift ? "Shift" + With : "") + name;
        }

        private static bool Parse(string keys, out uint mods, out uint key)
        {
            mods = key = 0;
            string[] parts = (keys ?? "").Split(new[] { With }, StringSplitOptions.None);
            foreach (KeyValuePair<int, string> n in Names) if (n.Value == parts[parts.Length - 1]) key = (uint)n.Key;
            if (parts.Contains("Ctrl")) mods |= Ctrl;
            if (parts.Contains("Alt")) mods |= Alt;
            if (parts.Contains("Shift")) mods |= Shift;
            // Written exactly as Name would write it, so each shortcut has one spelling.
            return key != 0 && (mods & (Ctrl | Alt)) != 0 && keys == Name((int)key, (mods & Ctrl) != 0, (mods & Alt) != 0, (mods & Shift) != 0);
        }

        private static Dictionary<int, string> MakeNames()
        {
            Dictionary<int, string> d = new Dictionary<int, string>();
            for (int k = 'A'; k <= 'Z'; k++) d[k] = ((char)k).ToString();
            for (int k = '0'; k <= '9'; k++) d[k] = ((char)k).ToString();
            for (int k = 1; k <= 12; k++) d[0x6F + k] = "F" + k;
            int[] codes = { 0xBA, 0xBB, 0xBC, 0xBD, 0xBE, 0xBF, 0xC0, 0xDB, 0xDC, 0xDD, 0xDE };
            for (int i = 0; i < codes.Length; i++) d[codes[i]] = ";=,-./`[\\]'"[i].ToString();
            return d;
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == WmHotkey)
            {
                try { pressed(); }
                catch (Exception) { }
                return;
            }
            base.WndProc(ref m);
        }

        [DllImport("user32.dll")] private static extern bool RegisterHotKey(IntPtr window, int id, uint modifiers, uint key);
        [DllImport("user32.dll")] private static extern bool UnregisterHotKey(IntPtr window, int id);
    }
}
