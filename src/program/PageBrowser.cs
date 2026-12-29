// Shows the panel's page with the Internet Explorer engine that comes with Windows. It goes nowhere else, and keeps none of a
// browser's own keys, such as F5 and Ctrl+P.
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using ComTypes = System.Runtime.InteropServices.ComTypes;

namespace ClipboardPanel
{
    public class PageBrowser : WebBrowser, IMessageFilter
    {
        private string page = "";
        private IntPtr engine;
        private DropIn drops;
        public Func<Keys, bool> TakeKey; // keys that are for the window around the page. True: it was one
        public string AnyKey = "";       // the box that takes every key, because a shortcut is picked in it. The page stops them there

        public PageBrowser()
        {
            ScriptErrorsSuppressed = true;
            ScrollBarsEnabled = false;
            AllowWebBrowserDrop = false;
            IsWebBrowserContextMenuEnabled = true; // only the search box shows it. The page turns it off everywhere else
            Application.AddMessageFilter(this);
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) Application.RemoveMessageFilter(this);
            base.Dispose(disposing);
        }

        // The page isn't told of the second of two quick presses, so two quick ones on Pause, or a press and then a drag, would do
        // half of what was asked. So they're passed on as ordinary presses, but not in the search box, where two pick a word.
        public bool PreFilterMessage(ref Message m)
        {
            const int LeftTwice = 0x203, MiddleTwice = 0x209;
            if (m.Msg != LeftTwice && m.Msg != MiddleTwice || engine == IntPtr.Zero || m.HWnd != engine) return false;
            int at = (int)(long)m.LParam;
            HtmlElement under = Document == null ? null : Document.GetElementFromPoint(new Point((short)at, (short)(at >> 16)));
            if (under != null && under.TagName == "INPUT") return false;
            Win.SendMessage(m.HWnd, m.Msg - 2, m.WParam, m.LParam);
            return true;
        }

        public void Open(string file)
        {
            page = new Uri(file).AbsoluteUri;
            Navigate(page);
        }

        // The window that really gets the mouse and keyboard.
        public IntPtr Engine
        {
            get
            {
                if (engine != IntPtr.Zero && Native.IsWindow(engine)) return engine;
                IntPtr w = Handle;
                foreach (string kind in new[] { "Shell Embedding", "Shell DocObject View", "Internet Explorer_Server" }) if (w != IntPtr.Zero) w = Win.FindWindowEx(w, IntPtr.Zero, kind, null);
                return engine = w;
            }
        }

        // Typing has to go to the page itself, and not to the window around it.
        public void TypeHere()
        {
            if (IsHandleCreated && Engine != IntPtr.Zero && Win.GetFocus() != Engine) Win.SetFocus(Engine);
        }

        // The engine takes drops itself, but doesn't tell a page where dropped files are.
        public bool TakeDrops(Action<string, string[]> dropped)
        {
            if (Engine == IntPtr.Zero) return false;
            if (drops == null) drops = new DropIn(dropped);
            RevokeDragDrop(Engine);
            return RegisterDragDrop(Engine, drops) == 0;
        }

        protected override void OnNavigating(WebBrowserNavigatingEventArgs e)
        {
            if (!string.Equals(e.Url.AbsoluteUri, page, StringComparison.OrdinalIgnoreCase)) e.Cancel = true;
            base.OnNavigating(e);
        }

        protected override void OnNewWindow(System.ComponentModel.CancelEventArgs e) { e.Cancel = true; }

        public override bool PreProcessMessage(ref Message m)
        {
            const int KeyDown = 0x100, SystemKeyDown = 0x104;
            if (m.Msg == KeyDown || m.Msg == SystemKeyDown)
            {
                Keys key = (Keys)(int)(long)m.WParam;
                if (TakeKey != null && TakeKey(key)) return true;
                if (!IsForTyping(key, ModifierKeys)) {
                    HtmlElement at = AnyKey == "" || Document == null ? null : Document.ActiveElement;
                    if (at == null || at.Id != AnyKey) return true;
                }
            }
            return base.PreProcessMessage(ref m);
        }

        // Whether a key is one that's used in the search box, and not one of the browser's own.
        public static bool IsForTyping(Keys key, Keys held)
        {
            bool ctrl = (held & Keys.Control) != 0, alt = (held & Keys.Alt) != 0;
            if (key >= Keys.F1 && key <= Keys.F24 || key == Keys.BrowserBack || key == Keys.BrowserForward || key == Keys.BrowserRefresh) return key == Keys.F4 && alt;
            if (alt && !ctrl) return key != Keys.Left && key != Keys.Right && key != Keys.Home;
            if (!ctrl || alt) return true; // Ctrl and Alt together type letters on some keyboards
            switch (key)
            {
                case Keys.A: case Keys.C: case Keys.V: case Keys.X: case Keys.Y: case Keys.Z:
                case Keys.Left: case Keys.Right: case Keys.Home: case Keys.End: case Keys.Back: case Keys.Delete: case Keys.Insert:
                case Keys.ControlKey: case Keys.ShiftKey: return true;
                default: return false;
            }
        }

        [DllImport("ole32.dll")] private static extern int RegisterDragDrop(IntPtr window, IDropIn target);
        [DllImport("ole32.dll")] private static extern int RevokeDragDrop(IntPtr window);
    }

    [ComImport, Guid("00000122-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IDropIn
    {
        void DragEnter(ComTypes.IDataObject data, int keys, long at, ref int effect);
        void DragOver(int keys, long at, ref int effect);
        void DragLeave();
        void Drop(ComTypes.IDataObject data, int keys, long at, ref int effect);
    }

    // Takes anything, always as a copy. The helper says so when it's something that can't be kept.
    public class DropIn : IDropIn
    {
        private readonly Action<string, string[]> dropped;
        public DropIn(Action<string, string[]> dropped) { this.dropped = dropped; }

        void IDropIn.DragEnter(ComTypes.IDataObject data, int keys, long at, ref int effect) { effect &= 1; }
        void IDropIn.DragOver(int keys, long at, ref int effect) { effect &= 1; }
        void IDropIn.DragLeave() { }
        void IDropIn.Drop(ComTypes.IDataObject data, int keys, long at, ref int effect)
        {
            effect &= 1;
            Take(new DataObject(data));
        }

        public void Take(IDataObject data)
        {
            string text = "";
            string[] files = new string[0];
            try { files = data.GetData(DataFormats.FileDrop) as string[] ?? files; }
            catch (Exception) { }
            try { if (files.Length == 0) text = data.GetData(DataFormats.UnicodeText) as string ?? ""; }
            catch (Exception) { }
            dropped(text, files);
        }
    }
}
