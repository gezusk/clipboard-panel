# Clipboard Panel

A clipboard history gadget for the Windows desktop sidebar. It keeps what you copy, sorted into tabs, and stays in view.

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

## How clips are kept

- Saved clips are encrypted to your Windows account with Windows' own data protection, in `%LOCALAPPDATA%\ClipboardPanel`. Nothing is sent anywhere.
- Text that looks like a password shows as dots, is never written to the disk, and is gone after 60 seconds unless you choose Keep. This is a guess from how the text looks, so it won't catch every password.
- Copies that a program marks as private, as password managers can, aren't kept at all.

Two things are written without encryption, because other programs have to read them:

- **Opening a text or picture clip** makes a temporary copy. It's deleted after about a day, or when the panel next starts.
- **While the panel is see-through,** the sidebar loads a picture of it from the gadget's own folder. Each one is deleted about a second later.

## What you need

- 64-bit Windows with .NET Framework 4.8. It was made and tested on Windows 11.
- A gadget sidebar, such as [8GadgetPack](https://8gadgetpack.net/). Windows no longer comes with one.

## Build and install

There's nothing to download first: the build uses the C# compiler that comes with Windows. In Windows PowerShell 5.1:

```powershell
powershell -NoProfile -Sta -ExecutionPolicy Bypass -File .\build.ps1
Invoke-Item .\dist\ClipboardPanel.gadget
```

The build runs every test before it makes the gadget. The tests use made-up clips, and never touch your clipboard or saved clips. The gadget isn't signed, so Windows shows "Unknown Publisher". To sign it yourself, give `-SignWith` a script that signs the file it gets as `-Path`.

GitHub also builds, tests and signs the gadget on every push to `main`. The finished gadget is under Artifacts in the run. This needs two repository secrets: `SIGN_PFX` (the code-signing certificate's .pfx file, as base64) and `SIGN_PFX_PASSWORD`. Without them the run fails, so an unsigned gadget is never handed out. Mind that a signature shows everything in the certificate to anyone who has the file.

To install a newer version over an older one, close the panel and restart the sidebar first.

## What's here

| | |
|---|---|
| `src/page` | the gadget's page and its settings window |
| `src/helper` | the C# helper that records, saves, searches and draws |
| `tests` | the tests. `FullSizeTest.ps1` tries 2,000 clips and is run by hand. |
| `build.ps1` | builds and tests the gadget |
| `.github` | builds and signs it on GitHub |
| `Check-Panel.ps1` | shows how the installed panel is doing. It only reads. |
