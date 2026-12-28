// A small Windows box for typing a name.
using System;
using System.Drawing;
using System.Text.RegularExpressions;
using System.Windows.Forms;

namespace ClipboardPanel
{
    public static class InputBox
    {
        public const int Most = 100;
        private const int Pad = 12;
        private static Form open;

        // Waits for an answer, and returns null if it's canceled.
        public static string Ask(string title, string label, string now)
        {
            IntPtr before = Native.GetForegroundWindow();
            using (Form f = Make(title, label, now))
            {
                Rectangle room = Screen.GetWorkingArea(Cursor.Position);
                f.Location = new Point(Math.Max(room.Left, Math.Min(Cursor.Position.X, room.Right - f.Width)), Math.Max(room.Top, Math.Min(Cursor.Position.Y, room.Bottom - f.Height)));
                f.Shown += delegate { Native.SetForegroundWindow(f.Handle); };
                open = f;
                try
                {
                    bool ok = f.ShowDialog() == DialogResult.OK;
                    return ok ? f.Controls["answer"].Text : null;
                }
                finally
                {
                    open = null;
                    if (Native.IsWindow(before)) Native.SetForegroundWindow(before);
                }
            }
        }

        public static void Close()
        {
            if (open != null) open.DialogResult = DialogResult.Cancel;
        }

        // Names are one line and not too long.
        public static string Clean(string s)
        {
            s = Regex.Replace(s ?? "", @"[\s\p{C}]+", " ").Trim();
            if (s.Length <= Most) return s;
            return s.Substring(0, char.IsHighSurrogate(s[Most - 1]) ? Most - 1 : Most).Trim();
        }

        public static Form Make(string title, string label, string now)
        {
            Form f = new Form
            {
                Text = title, FormBorderStyle = FormBorderStyle.FixedDialog, MaximizeBox = false, MinimizeBox = false, ShowInTaskbar = false, TopMost = true,
                StartPosition = FormStartPosition.Manual, Font = new Font("Segoe UI", 12, GraphicsUnit.Pixel), // so it fits at any display scale
                AutoScaleMode = AutoScaleMode.None, ClientSize = new Size(340, 112)
            };
            Label words = new Label { Text = label, AutoSize = true, Location = new Point(Pad, Pad), UseMnemonic = false };
            TextBox box = new TextBox { Name = "answer", MaxLength = Most, Text = now, Location = new Point(Pad, 34), Width = 340 - 2 * Pad };
            Button ok = new Button { Text = "OK", DialogResult = DialogResult.OK, Size = new Size(80, 27), Location = new Point(340 - Pad - 168, 72) };
            Button cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, Size = new Size(80, 27), Location = new Point(340 - Pad - 80, 72) };
            f.Controls.AddRange(new Control[] { box, ok, cancel, words });
            f.AcceptButton = ok;
            f.CancelButton = cancel;
            box.SelectAll();
            return f;
        }
    }
}
