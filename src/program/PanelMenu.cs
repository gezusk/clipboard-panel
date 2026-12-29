// The panel's own menu. Right-clicking an empty part of the panel opens it, and so does the icon by the clock.
using System;
using System.Collections.Generic;
using System.Linq;

namespace ClipboardPanel
{
    public class PanelMenu
    {
        public Func<string[], bool[], int> Pick = PopupMenu.PickTicked; // tests replace it
        private readonly PanelWindow window;
        private readonly Setup setup;
        private readonly Action exit;

        private class Choice
        {
            public string Words;
            public bool Ticked;
            public Action Do;
        }

        public PanelMenu(PanelWindow window, Setup setup, Action exit)
        {
            this.window = window;
            this.setup = setup;
            this.exit = exit;
        }

        // From the icon by the clock.
        public void OpenSoon() { window.Panel.OpenSoon(Open); }

        public void Open()
        {
            Panel panel = window.Panel;
            bool running = panel.Running; // not while something else has the clips open, and then there's nothing to set or pause
            List<Choice> all = new List<Choice>();
            if (running)
            {
                all.Add(new Choice { Words = "Settings...", Do = window.OpenSettings });
                all.Add(new Choice { Words = "-" });
            }
            all.Add(new Choice { Words = "Lock position and size", Ticked = window.Locked, Do = () => window.Locked = !window.Locked });
            all.Add(new Choice { Words = "Always on top", Ticked = window.OnTop, Do = () => window.OnTop = !window.OnTop });
            if (running) all.Add(new Choice { Words = "Pause", Ticked = panel.IsPaused, Do = () => panel.Pause(!panel.IsPaused) });
            all.Add(new Choice { Words = "Start with Windows", Ticked = setup.StartsWithWindows, Do = () => setup.StartsWithWindows = !setup.StartsWithWindows });
            all.Add(new Choice { Words = "-" });
            all.Add(window.Visible ? new Choice { Words = "Hide", Do = window.HidePanel } : new Choice { Words = "Show", Do = window.ShowPanel });
            all.Add(new Choice { Words = "Exit", Do = exit });
            int chosen = Pick(all.Select(c => c.Words).ToArray(), all.Select(c => c.Ticked).ToArray());
            if (chosen >= 0 && all[chosen].Do != null) all[chosen].Do();
        }
    }
}
