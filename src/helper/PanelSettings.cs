// The functions the settings window calls. Nothing is saved, cleared or changed until OK, which calls SaveSettings.
using System;
using System.Collections.Generic;
using System.IO;

namespace ClipboardPanel
{
    public partial class Panel
    {
        private const string NotClearing = "Your settings couldn't be read, so old clips aren't being cleared. ";
        private const string CantReadSettings = NotClearing + "Open the settings and press OK.";
        private const string UsedElsewhere = " is used by another program";

        private SettingsFile settingsFile;
        private Settings settings;  // as saved
        private bool shortcutTaken; // another program had the shortcut when the panel wanted it

        // What's saved, and anything the window should say when it opens.
        public string ReadSettings()
        {
            return Try(delegate
            {
                string message = !settingsFile.Trusted ? NotClearing + "Press OK to use the ones shown here." : shortcutTaken ? settings.Shortcut + UsedElsewhere : "";
                return Json(Map("clearDays", settings.ClearDays, "mostClips", settings.MostClips, "imageMb", settings.ImageMb, "shortcutOn", settings.ShortcutOn, "shortcut", settings.Shortcut, "message", message,
                    "style", LookOf(settings.Style), "usual", LookOf(new Style())));
            });
        }

        // How many clips would be cleared if these were saved now.
        public string TrySettings(string json)
        {
            return Try(delegate
            {
                Settings wanted = Wanted(json);
                lock (gate) return Json(Map("clears", history.WouldClear(Now, wanted)));
            });
        }

        // OK in the settings window.
        public string SaveSettings(string json)
        {
            return Try(delegate
            {
                Settings wanted = Wanted(json);
                UseShortcut(settings); // it's let go while the shortcut box has the cursor
                string taken = null;
                if (!Hotkey.Change(wanted.Shortcut, wanted.ShortcutOn))
                {
                    taken = wanted.Shortcut;
                    wanted.Shortcut = settings.Shortcut;
                    wanted.ShortcutOn = settings.ShortcutOn;
                }
                byte[] picture = null;
                bool newPicture = false;
                try
                {
                    if (wanted.Style.Wallpaper != "own") walls.Forget();
                    newPicture = walls.IsTrying;
                    picture = walls.Keep();
                    settingsFile.Save(wanted);
                }
                catch (Exception)
                {
                    if (newPicture) walls.PutBack(picture);
                    UseShortcut(settings);
                    ForgetTrying();
                    throw new PanelException("The settings couldn't be saved, so nothing was changed");
                }
                lock (gate)
                {
                    if (notice == CantReadSettings) notice = "";
                    shortcutTaken = taken != null && taken == wanted.Shortcut && wanted.ShortcutOn;
                    if (taken != null) Say(taken + UsedElsewhere + (shortcutTaken ? "" : wanted.ShortcutOn ? ". The shortcut is still " + wanted.Shortcut + "." : ". The shortcut is still off."), NoticeSeconds);
                    settings = wanted;
                    trying = null;
                    looks++;
                    extra++;
                    Tidy();
                }
                return Done;
            });
        }

        // Cancel, or the window closed some other way.
        public string CancelSettings()
        {
            ForgetTrying();
            return HoldShortcut(false);
        }

        // While the shortcut box has the cursor, the shortcut is let go, so pressing it types it there instead of using it.
        public string HoldShortcut(bool on)
        {
            return Try(delegate
            {
                if (on) Hotkey.LetGo();
                else UseShortcut(settings);
                return Done;
            });
        }

        // The keys pressed in the shortcut box, by name, and why they can't be the shortcut, if they can't.
        public string CheckShortcut(int key, bool ctrl, bool alt, bool shift)
        {
            return Try(delegate
            {
                string keys = Hotkey.Name(key, ctrl, alt, shift), message = keys == "" ? "That key can't be used" : Hotkey.WhyNot(keys);
                if (message == "" && !Hotkey.IsFree(keys)) message = keys + UsedElsewhere;
                return Json(Map("keys", keys, "message", message));
            });
        }

        private void UseShortcut(Settings s) { shortcutTaken = !Hotkey.Change(s.Shortcut, s.ShortcutOn); }

        private Settings Wanted(string json)
        {
            try { return Settings.Read(json, settings); }
            catch (InvalidDataException) { throw new PanelException("The settings window sent something that can't be read"); }
        }
    }
}
