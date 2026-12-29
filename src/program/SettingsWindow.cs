// The settings window: its page, with OK and Cancel under it. The page shows changes on the panel at once, and says whether
// the window may close when OK is pressed. Closed any other way, everything goes back to how it was.
using System;
using System.Drawing;
using System.IO;
using System.Windows.Forms;

namespace ClipboardPanel
{
    public class SettingsWindow : Form
    {
        public const int PageWidth = 300, PageHeight = 400, Foot = 46;

        public readonly PageBrowser Page;
        private readonly string pageFolder;
        private bool accepted;

        public SettingsWindow(Panel panel, string pageFolder, Icon icon)
        {
            this.pageFolder = pageFolder;
            Text = "Clipboard Panel settings";
            if (icon != null) Icon = icon;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = MinimizeBox = ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            BackColor = Color.FromArgb(0xe9, 0xe9, 0xe9);
            Font = new Font("Segoe UI", 9f);
            ClientSize = new Size(PageWidth, PageHeight + Foot);

            Page = new PageBrowser { Bounds = new Rectangle(0, 0, PageWidth, PageHeight), ObjectForScripting = panel, AnyKey = "keys", TakeKey = Take, TabIndex = 0 };
            Button ok = new Button { Text = "OK", Bounds = new Rectangle(116, PageHeight + 10, 80, 26), TabIndex = 1, FlatStyle = FlatStyle.System };
            Button cancel = new Button { Text = "Cancel", Bounds = new Rectangle(204, PageHeight + 10, 80, 26), TabIndex = 2, FlatStyle = FlatStyle.System };
            ok.Click += delegate { Accept(); };
            cancel.Click += delegate { Close(); };
            AcceptButton = ok;
            CancelButton = cancel;
            Controls.AddRange(new Control[] { Page, ok, cancel });
            ActiveControl = Page;
        }

        protected override void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            Page.Open(Path.Combine(pageFolder, "settings.html"));
        }

        // OK. The page can say no once, when there's a warning that hasn't been on screen yet.
        public void Accept()
        {
            object may = AskPage(true);
            if (may is bool && !(bool)may) return;
            accepted = true;
            Close();
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (!accepted) AskPage(false);
            base.OnFormClosing(e);
        }

        protected override void OnActivated(EventArgs e)
        {
            base.OnActivated(e);
            if (ActiveControl == Page) Page.TypeHere();
        }

        private object AskPage(bool ok)
        {
            try { return Page.Document == null ? null : Page.Document.InvokeScript("closing", new object[] { ok }); }
            catch (Exception) { return null; }
        }

        // Enter is OK and Esc is Cancel, but not while a list is open or the shortcut box takes the keys.
        private bool Take(Keys key)
        {
            if (key != Keys.Enter && key != Keys.Escape) return false;
            HtmlElement at = Page.Document == null ? null : Page.Document.ActiveElement;
            if (at != null && (at.TagName == "SELECT" || key == Keys.Enter && at.Id == "keys")) return false;
            BeginInvoke(key == Keys.Enter ? (Action)Accept : Close);
            return true;
        }
    }
}
