# Clipboard Panel

A clipboard history panel for the Windows desktop. It keeps what you copy, sorted into tabs, and stays in view. It's one small program, and it doesn't need a gadget sidebar.

![The Text, Media and Pinned tabs, a search, and the filters](pictures/panel.png)

*Made-up clips. The plain squares stand in for the icons of your own programs.*

## What it does

- **Tabs** for text, media, files and pinned clips.
- **Click** a clip to copy it, or **drag** it into another program. **Middle-click** deletes it.
- **Click its icon** to open it in the program Windows uses for that kind of file. **Right-click** for Open With..., Copy as plain text, Pin, Name and groups.
- **Search** as you type, on every tab at once. Filter by date, type and the program it was copied from.
- **Keyboard:** a shortcut (Ctrl + ` unless you change it) jumps to the search box. The arrows choose a clip, Enter pastes it, and Shift + Enter pastes it as plain text.
- **Limits you choose:** how many clips, how many days, and how much room for pictures. Pinned clips are never cleared.
- **Looks:** colors, font, wallpaper, transparency and size.
- **Place:** drag an empty part to move it, and the corner or an edge to resize it. **Lock position and size** prevents both by accident, and **Always on top** keeps it over other windows.

Right-click an empty part of the panel, or its icon by the clock, for the settings and the rest of the menu.

## How clips are kept

- Saved clips are encrypted to your Windows account with Windows' own data protection, in `%LOCALAPPDATA%\ClipboardPanel`. Nothing is sent anywhere.
- Text that looks like a password shows as dots, is never written to the disk, and is gone after 60 seconds unless you choose Keep. This is a guess from how the text looks, so it won't catch every password.
- Copies that a program marks as private, as password managers can, aren't kept at all.

One thing is written without encryption, because other programs have to read it: opening a text or picture clip makes a temporary copy. It's deleted after about a day, or when the panel next starts.

## What you need

64-bit Windows with .NET Framework 4.8. It was made and tested on Windows 11.

## Install

Download `ClipboardPanel.exe` from [Releases](https://github.com/gezusk/clipboard-panel/releases/latest), open it and choose **Yes**. It installs for your account only, so it doesn't need administrator rights. It's added to the Start menu and starts with Windows, which you can turn off in the panel's menu.

It isn't signed, so Windows or your antivirus may warn about it or block it. If you'd rather not trust a download, build it yourself.

- **To update,** open the newer `ClipboardPanel.exe`. It replaces the old one and keeps your clips and settings.
- **To remove it,** use Installed apps in Windows' settings. It asks whether to delete your saved clips too.

### Coming from the gadget

Version 1.0 was a gadget for the desktop sidebar. The program uses the same saved clips, pins and settings, so there's nothing to copy over. Close the gadget first, because only one of them can have the clips open.

The gadget is still under [version 1.0](https://github.com/gezusk/clipboard-panel/releases/tag/v1.0).

## Build it yourself

The build needs nothing extra: it uses the C# compiler that comes with Windows. In Windows PowerShell 5.1:

```powershell
powershell -NoProfile -Sta -ExecutionPolicy Bypass -File .\build.ps1
Invoke-Item .\dist\ClipboardPanel.exe
```

The build runs every test before it hands over the program. The tests use made-up clips, and never touch your clipboard or saved clips. To sign the program yourself, give `-SignWith` a script that signs the file it gets as `-Path`.

GitHub also builds and tests it on every push to `main`. It doesn't sign it. The downloads under Releases are added by hand.

## What's here

| | |
|---|---|
| `src/program` | the window, its menu, the settings window and installing |
| `src/page` | the pages shown in the panel and in the settings window |
| `src/helper` | the part that records, saves, searches and draws |
| `tests` | the tests. `FullSizeTest.ps1` tries 2,000 clips and is run by hand. |
| `build.ps1` | builds and tests the program |
| `.github` | builds and tests it on GitHub |
| `Check-Panel.ps1` | shows how the installed panel is doing. It only reads. |
