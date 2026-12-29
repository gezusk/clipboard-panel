// A normal Windows menu at the mouse.
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace ClipboardPanel
{
    public static class PopupMenu
    {
        private const uint Gray = 0x1, Ticked = 0x8, Submenu = 0x10, Line = 0x800;
        private const uint ReturnChoice = 0x100, NoMessages = 0x80, EitherButton = 0x2;

        // Waits for a choice and returns its place in the list, or -1 if the menu was closed without one.
        // A title is shown above the choices and can't be chosen. Neither can a choice marked gray.
        // Choices like "Move to\nWork" that follow each other share a submenu, here "Move to". It's gray when they all are.
        public static int Pick(string title, string[] items, bool[] gray) { return Show(Make(title, items, gray)); }

        // The panel's own menu: choices that can have a check mark, and "-" for a line.
        public static int PickTicked(string[] items, bool[] ticked) { return Show(MakeTicked(items, ticked)); }

        private static int Show(IntPtr menu)
        {
            IntPtr before = Native.GetForegroundWindow();
            NativeWindow owner = new NativeWindow();
            try
            {
                owner.CreateHandle(new CreateParams { Style = unchecked((int)0x80000000), ExStyle = 0x80 }); // never shown
                Point at;
                GetCursorPos(out at);
                Native.SetForegroundWindow(owner.Handle); // without this, clicking elsewhere wouldn't close the menu
                int choice = TrackPopupMenuEx(menu, ReturnChoice | NoMessages | EitherButton, at.X, at.Y, owner.Handle, IntPtr.Zero) - 1;
                if (Native.GetForegroundWindow() == owner.Handle && Native.IsWindow(before)) Native.SetForegroundWindow(before);
                return choice;
            }
            finally
            {
                DestroyMenu(menu);
                owner.DestroyHandle();
            }
        }

        // Builds the menu without showing it. A choice's number is its place in the list, counted from 1.
        public static IntPtr Make(string title, string[] items, bool[] gray)
        {
            IntPtr menu = CreatePopupMenu();
            if (!string.IsNullOrEmpty(title))
            {
                AppendMenu(menu, Gray, UIntPtr.Zero, title);
                AppendMenu(menu, Line, UIntPtr.Zero, null);
            }
            for (int i = 0; i < items.Length; i++)
            {
                int cut = items[i].IndexOf('\n');
                if (cut < 0) { Add(menu, i, items[i], gray); continue; }
                string name = items[i].Substring(0, cut + 1);
                IntPtr inner = CreatePopupMenu();
                bool all = true;
                for (; ; i++)
                {
                    Add(inner, i, items[i].Substring(name.Length), gray);
                    all &= gray != null && gray[i];
                    if (i + 1 == items.Length || !items[i + 1].StartsWith(name, StringComparison.Ordinal)) break;
                }
                AppendMenu(menu, Submenu | (all ? Gray : 0), new UIntPtr((ulong)inner.ToInt64()), name.TrimEnd().Replace("&", "&&"));
            }
            return menu;
        }

        public static IntPtr MakeTicked(string[] items, bool[] ticked)
        {
            IntPtr menu = CreatePopupMenu();
            for (int i = 0; i < items.Length; i++)
            {
                if (items[i] == "-") AppendMenu(menu, Line, UIntPtr.Zero, null);
                else AppendMenu(menu, ticked[i] ? Ticked : 0, new UIntPtr((uint)i + 1), items[i].Replace("&", "&&"));
            }
            return menu;
        }

        private static void Add(IntPtr menu, int i, string words, bool[] gray)
        {
            AppendMenu(menu, gray != null && gray[i] ? Gray : 0, new UIntPtr((uint)i + 1), words.Replace("&", "&&"));
        }

        public static void Close() { EndMenu(); }

        [StructLayout(LayoutKind.Sequential)] private struct Point { public int X, Y; }
        [DllImport("user32.dll")] private static extern IntPtr CreatePopupMenu();
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern bool AppendMenu(IntPtr menu, uint flags, UIntPtr id, string text);
        [DllImport("user32.dll")] private static extern int TrackPopupMenuEx(IntPtr menu, uint flags, int x, int y, IntPtr owner, IntPtr area);
        [DllImport("user32.dll")] private static extern bool DestroyMenu(IntPtr menu);
        [DllImport("user32.dll")] private static extern bool EndMenu();
        [DllImport("user32.dll")] private static extern bool GetCursorPos(out Point at);
    }
}
