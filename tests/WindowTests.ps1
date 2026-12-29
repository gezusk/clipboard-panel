# Runs the panel in its real window, far off the screen, with a stand-in clipboard, mouse and menu. It shows nothing on the
# screen and never takes the keyboard.
# Run in Windows PowerShell 5.1:  powershell -Sta -File WindowTests.ps1 -Dll <ClipboardPanel.exe> -Page <folder with main.html>
param([Parameter(Mandatory)][string]$Dll, [Parameter(Mandatory)][string]$Page, [string]$Picture)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'PageHost.ps1')
$failed = 0; $passed = 0
function Check([string]$Name, $Actual, $Expected) { if ("$Actual" -ceq "$Expected") { $script:passed++; "PASS  window: $Name" } else { "FAIL  window: $Name  (expected '$Expected', got '$Actual')"; $script:failed++ } }
Add-Type @'
using System; using System.Runtime.InteropServices; using System.Runtime.InteropServices.ComTypes; using System.Text;
public static class Real {
    [StructLayout(LayoutKind.Sequential)] public struct Edges { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] public struct Spot { public int X, Y; }
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr w, out Edges e);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr w, int i);
    [DllImport("user32.dll")] static extern bool GetLayeredWindowAttributes(IntPtr w, out uint key, out byte alpha, out uint flags);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Spot p);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr w, uint which);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr w);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr w, uint m, IntPtr a, IntPtr b);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetProp(IntPtr w, string name);
    public static string At(IntPtr w) { Edges e; GetWindowRect(w, out e); return e.L + "," + e.T + " " + (e.R - e.L) + "x" + (e.B - e.T); }
    public static bool OnTop(IntPtr w) { return (GetWindowLong(w, -20) & 8) != 0; }
    public static bool OnTaskbar(IntPtr w) { return (GetWindowLong(w, -20) & 0x80) == 0; }
    public static int Alpha(IntPtr w) { uint k, f; byte a; GetLayeredWindowAttributes(w, out k, out a, out f); return a; }
    public static bool Shows(IntPtr w) { return IsWindowVisible(w); }
    public static IntPtr Under(int x, int y) { return GetAncestor(WindowFromPoint(new Spot { X = x, Y = y }), 2); }
    public static void Mouse(IntPtr w, uint message, int x, int y) { PostMessage(w, message, (IntPtr)(message == 0x201 || message == 0x203 ? 1 : 0), (IntPtr)((y << 16) | (x & 0xFFFF))); }
    public static void Key(IntPtr w, int key) { PostMessage(w, 0x100, (IntPtr)key, (IntPtr)1); PostMessage(w, 0x101, (IntPtr)key, new IntPtr(unchecked((int)0xC0000001))); }
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr w, uint m, IntPtr a, IntPtr b);
    public static string Shutdown(IntPtr w) { string may = SendMessage(w, 0x11, IntPtr.Zero, IntPtr.Zero).ToString(); SendMessage(w, 0x16, (IntPtr)1, IntPtr.Zero); return may; }
    // As if these keys were down, for this script's own thread only. The PC's real keyboard isn't touched.
    [DllImport("user32.dll")] static extern bool SetKeyboardState(byte[] keys);
    public static void Hold(int[] keys) { byte[] all = new byte[256]; foreach (int k in keys) all[k] = 0x80; SetKeyboardState(all); }
    public static bool TakesDrops(IntPtr w) { return GetProp(w, "OleDropTargetInterface") != IntPtr.Zero; }

    // Drops something the way Windows does: through the window's drop target, with drag data made by Windows, not by .NET.
    [DllImport("shell32.dll", PreserveSig = false)] static extern void SHCreateDataObject(IntPtr folder, uint many, IntPtr items, IntPtr inner, ref Guid kind, out IntPtr made);
    delegate int EnterOrDrop(IntPtr me, IntPtr data, int keys, long at, ref int effect);
    delegate int Over(IntPtr me, int keys, long at, ref int effect);
    static T Slot<T>(IntPtr o, int n) { return (T)(object)Marshal.GetDelegateForFunctionPointer(Marshal.ReadIntPtr(Marshal.ReadIntPtr(o), n * IntPtr.Size), typeof(T)); }
    public static string Drop(IntPtr w, string text, string file, int x, int y) {
        Guid kind = new Guid("0000010E-0000-0000-C000-000000000046"), target = new Guid("00000122-0000-0000-C000-000000000046"); IntPtr data, it;
        SHCreateDataObject(IntPtr.Zero, 0, IntPtr.Zero, IntPtr.Zero, ref kind, out data);
        byte[] b = file == "" ? Encoding.Unicode.GetBytes(text + "\0") : new byte[20 + (file.Length + 2) * 2];
        if (file != "") { b[0] = 20; b[16] = 1; Encoding.Unicode.GetBytes(file).CopyTo(b, 20); }
        FORMATETC f = new FORMATETC { cfFormat = (short)(file == "" ? 13 : 15), dwAspect = DVASPECT.DVASPECT_CONTENT, lindex = -1, tymed = TYMED.TYMED_HGLOBAL };
        STGMEDIUM m = new STGMEDIUM { tymed = TYMED.TYMED_HGLOBAL, unionmember = Marshal.AllocHGlobal(b.Length) }; Marshal.Copy(b, 0, m.unionmember, b.Length);
        ((IDataObject)Marshal.GetObjectForIUnknown(data)).SetData(ref f, ref m, true);
        Marshal.ThrowExceptionForHR(Marshal.QueryInterface(GetProp(w, "OleDropTargetInterface"), ref target, out it));
        int enter = 7, over = 7, drop = 7; long at = ((long)y << 32) | (uint)x;
        int a = Slot<EnterOrDrop>(it, 3)(it, data, 1, at, ref enter), c = Slot<Over>(it, 4)(it, 1, at, ref over), d = Slot<EnterOrDrop>(it, 6)(it, data, 0, at, ref drop);
        Marshal.Release(it); Marshal.Release(data);
        return a + c + d + " " + enter + over + drop;
    }
}
'@
# Windows makes no window taller than the real screen, not even one that's off it, and the panel is 1,000 high here.
$high = [Windows.Forms.SystemInformation]::VirtualScreen.Height
if ($high -lt 1000 -and -not $env:CI) { "The window checks were left out: they need a screen at least 1,000 pixels high, and this one is $high."; 'All 0 passed'; return }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('ClipboardPanelWindow-' + [guid]::NewGuid().ToString('N')); [void](New-Item -ItemType Directory $tmp)
$w = $null
try {
    [void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Dll))
    . (Join-Path $PSScriptRoot 'MadeUp.ps1')
    [Dropper]::StayBack()

    $files = "$tmp\data\page"; [ClipboardPanel.PageFiles]::Unpack($files)
    Check 'the page inside the program is written out whole' (@(Get-ChildItem $files -Recurse -File).Count) (@(Get-ChildItem $Page -Recurse -File).Count)
    [IO.File]::WriteAllText("$files\main.js", 'changed'); $old = (Get-Item "$files\main.css").LastWriteTimeUtc; [ClipboardPanel.PageFiles]::Unpack($files)
    Check 'one that was changed is put back, and the others are left alone' "$([IO.File]::ReadAllText("$files\main.js") -eq [IO.File]::ReadAllText("$Page\main.js")) $((Get-Item "$files\main.css").LastWriteTimeUtc -eq $old)" 'True True'

    # The names below are made up, so a panel that's really open on this PC isn't touched. With no stand-in, Run would open a panel.
    $name = 'ClipboardPanelTest-' + [guid]::NewGuid().ToString('N'); $made = $false; $one = New-Object Threading.Mutex $true, "Local\$name", ([ref]$made)
    $asked = New-Object Threading.EventWaitHandle $false, 'AutoReset', "Local\$name show"; $told = New-Object Threading.EventWaitHandle $false, 'AutoReset', "Local\$name close"
    if (-not $made) { throw 'The stand-in for an open panel could not be made.' }
    Check 'a second copy asks the first to show itself, and ends' "$([ClipboardPanel.Program]::Run($name, "$tmp\never", $null)) $($asked.WaitOne(0)) $(Test-Path "$tmp\never")" '0 True False'
    $other = [PowerShell]::Create().AddScript({ param($n) [Reflection.Assembly]::LoadWithPartialName('System') | Out-Null; $m = [Threading.Mutex]::OpenExisting("Local\$n"); [void]$m.WaitOne(); $e = [Threading.EventWaitHandle]::OpenExisting("Local\$n close"); $i = [Threading.EventWaitHandle]::OpenExisting("Local\$n in"); [void]$i.Set(); $i.Dispose(); [void]$e.WaitOne(15000); Start-Sleep -Milliseconds 3000; $m.ReleaseMutex(); $m.Dispose() }).AddArgument($name)
    $in = New-Object Threading.EventWaitHandle $false, 'AutoReset', "Local\$name in"; $h = $other.BeginInvoke(); $one.ReleaseMutex(); if (-not $in.WaitOne(15000)) { throw 'The stand-in for an open panel did not start.' }; $in.Dispose()
    Check 'one that is still saving is waited for, but not forever' "$([ClipboardPanel.Program]::CloseRunning($name, 1)) $([ClipboardPanel.Program]::CloseRunning($name, 10))" 'False True'; $other.EndInvoke($h)
    $asked.Dispose(); $told.Dispose(); $one.Dispose(); Check 'none is open' ([ClipboardPanel.Program]::CloseRunning($name, 1)) $true
    Check 'without a file of its own, as here, it installs nothing' ([ClipboardPanel.Program]::Main([string[]]@())) 1
    $places = New-Object ClipboardPanel.Places; $places.Program = "$tmp\made up\ClipboardPanel.exe"; $key = 'Software\ClipboardPanelTests-' + [guid]::NewGuid().ToString('N'); $places.RunKey = "$key\Run"; $places.ApprovedKey = "$key\Approved"; $places.AppsKey = "$key\Apps"; $setup = New-Object ClipboardPanel.Setup $places, 'none'
    $icon = [ClipboardPanel.Program].GetMethod('SmallIcon', [Reflection.BindingFlags]'NonPublic,Static').Invoke($null, @()); Check 'the icon by the clock' "$($icon.Width)x$($icon.Height)" "$([Windows.Forms.SystemInformation]::SmallIconSize.Width)x$([Windows.Forms.SystemInformation]::SmallIconSize.Height)"; $icon.Dispose()

    # Two made-up screens, both far off the real ones.
    $script:main = New-Object Drawing.Rectangle -20000, -20000, 3000, 1392; $script:side = New-Object Drawing.Rectangle -22000, -20000, 1920, 1040
    $script:screens = [Drawing.Rectangle[]]($main, $side)
    function Quiet([int]$Ms = 350) { $t = [Diagnostics.Stopwatch]::StartNew(); while ($t.ElapsedMilliseconds -lt $Ms) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 5 } }
    function New-Window([string]$Data = "$tmp\data") {
        $x = NewPanel; $x.DataFolder = $Data; $x.MouseOver = { $script:over }
        $n = New-Object ClipboardPanel.PanelWindow $x, $files; $n.Screens = { $script:screens }; $n
    }
    $script:over = $false
    # The whole program, start to end, with the window above in place of one on the screen. Other copies ask it to show itself and to close.
    $script:inside = $null; $make = [Func[string, ClipboardPanel.PanelWindow]] { param($pages) $script:inside = New-Window "$tmp\whole"; $script:inside }
    $other = [PowerShell]::Create().AddScript({ param($n, $folder)
        $t = [Diagnostics.Stopwatch]::StartNew(); while (-not (Test-Path "$folder\panel.lock") -and $t.ElapsedMilliseconds -lt 15000) { Start-Sleep -Milliseconds 50 }; Start-Sleep -Milliseconds 500
        $second = [ClipboardPanel.Program]::Run($n, "$folder-second", $null); $closed = [ClipboardPanel.Program]::CloseRunning($n, 15); "$second $closed $(Test-Path "$folder\panel.lock") $(Test-Path "$folder-second")" }).AddArgument($name).AddArgument("$tmp\whole")
    $h = $other.BeginInvoke(); $code = [ClipboardPanel.Program]::Run($name, "$tmp\whole", $setup, $make)
    Check 'the whole program: a second copy ends, and asked to close, it lets go of the clips and ends' "$code $($other.EndInvoke($h))" '0 0 True False False'
    Check 'its window is gone too' $script:inside.IsDisposed $true

    # Started while the gadget has the clips
    [void](New-Item -ItemType Directory "$tmp\busy"); $gadget = [IO.File]::Open("$tmp\busy\panel.lock", 'Create', 'ReadWrite', 'None')
    $w = New-Window "$tmp\busy"; $w.Open(); Pump { $w.Page.ReadyState -eq 'Complete' -and "$($w.Page.Document.GetElementById('problem').InnerText)" }
    Check 'while the gadget has the clips, it says what to do' $w.Page.Document.GetElementById('problem').InnerText "Your clips are open in the Clipboard Panel gadget. Close the gadget, and they'll show here."
    $menu = New-Object ClipboardPanel.PanelMenu $w, $setup, { }; $menu.Pick = { param($items, $ticked) $script:list = $items -join ','; -1 }; $menu.Open()
    Check 'and the menu leaves out what needs them' $script:list 'Lock position and size,Always on top,Start with Windows,-,Hide,Exit'
    # Opened the way a person does: by the icon by the clock, and by a right-click on the panel
    $w.Panel.OwnMenu = [Action] { $menu.Open() }
    $script:list = ''; $menu.OpenSoon(); Pump { $script:list } 2; Check 'the icon by the clock opens its menu while the clips are held' $script:list 'Lock position and size,Always on top,Start with Windows,-,Hide,Exit'
    $script:list = ''; [Real]::Mouse($w.Page.Engine, 0x204, 140, 700); [Real]::Mouse($w.Page.Engine, 0x205, 140, 700); Pump { $script:list } 2; Check 'and so does a right-click on the panel' $script:list 'Lock position and size,Always on top,Start with Windows,-,Hide,Exit'
    function Drag-It([int]$X, [int]$Y) { $script:down = $true; $script:at = At ($w.Left + $X) ($w.Top + $Y); [Real]::Mouse($w.Page.Engine, 0x201, $X, $Y); Quiet 100; $script:at = At ($script:at.X - 300) ($script:at.Y + 50); Quiet 200; $script:down = $false; [Real]::Mouse($w.Page.Engine, 0x202, $X, $Y); Quiet 300 }
    $was = $w.Bounds; Drag-It 140 700; Check 'it can be moved while it waits' "$($w.Left - $was.Left),$($w.Top - $was.Top) $($w.Width)x$($w.Height)" '-300,50 280x1000'
    $was = $w.Bounds; Drag-It 272 992; Check 'but not resized, as the size is saved with the clips'' settings' $w.Bounds $was
    if ($Picture) { [PageView]::Save($w.Page.Document.DomDocument, 280, 1000, ($Picture -replace '\.png$', '-held.png')) }
    $gadget.Dispose(); Pump { $w.Panel.Running }; Pump { $w.Page.Document.GetElementById('problem').Style -match 'none' }
    Check 'once it closes, the clips open by themselves' "$($w.Panel.Running) $($w.Page.Document.GetElementById('problem').Style -match 'none')" 'True True'
    $script:list = ''; $menu.OpenSoon(); Pump { $script:list } 2; Check 'and the menu is whole' $script:list 'Settings...,-,Lock position and size,Always on top,Pause,Start with Windows,-,Hide,Exit'
    $w.Panel.Stop(); [void]$w.Panel.Begin(); $script:list = ''; $menu.OpenSoon(); Pump { $script:list } 2; Check 'and after stopping and starting again' ($script:list -like 'Settings...,*') $true
    $w.Dispose(); $w = $null

    $w = New-Window; $p = $w.Panel; $w.Open(); Pump { $w.Page.ReadyState -eq 'Complete' -and (Test-Path "$tmp\data\panel.lock") }
    function El([string]$Id) { $w.Page.Document.GetElementById($Id) }
    function Rows-Shown { @($w.Page.Document.GetElementById('list').Children | Where-Object { $_.GetAttribute('className') -match '\brow\b' }).Count }
    Quiet
    Check 'it opens at the right edge of the main screen' ([Real]::At($w.Handle)) '-17288,-19992 280x1000'
    Check 'with the page in its old mode, and no error on it' "$($w.Page.Document.InvokeScript('eval', @('document.documentMode'))) $((El 'problem').Style -match 'block')" '5 False'
    Check 'not on the taskbar, and not on top' "$([Real]::OnTaskbar($w.Handle)) $([Real]::OnTop($w.Handle))" 'False False'
    $script:incoming = & Data @{ UnicodeText = 'made up' }; $p.Recorder.Changed(); Pump { (Rows-Shown) -eq 1 }; Check 'a copy shows' (Rows-Shown) 1
    $engine = $w.Page.Engine; Check 'the page takes drops' ([Real]::TakesDrops($engine)) $true

    # Presses as Windows sends them. The mouse itself is made up.
    function Press-On([int]$X, [int]$Y) { $script:down = $true; $script:at = At ($w.Left + $X) ($w.Top + $Y); [Real]::Mouse($engine, 0x201, $X, $Y); Quiet 80 }
    function Move-By([int]$X, [int]$Y) { $script:at = At ($script:at.X + $X) ($script:at.Y + $Y); Quiet 120 }
    function Let-Go([int]$X, [int]$Y) { $script:down = $false; [Real]::Mouse($engine, 0x202, $X, $Y); Quiet 250 }
    $script:written = $null; Press-On 100 100; Let-Go 100 100; Pump { $script:written }; Check 'a press on a clip copies it' $script:written.GetData('UnicodeText', $false) 'made up'
    Check 'and leaves the panel where it is' ([Real]::At($w.Handle)) '-17288,-19992 280x1000'
    Press-On 140 700; Move-By -500 100; Check 'dragging an empty part moves it' ([Real]::At($w.Handle)) '-17788,-19892 280x1000'
    Check 'and the picture window with it' ([Real]::At($w.Picture.Handle)).Split(' ')[0] '-17788,-19892'; Let-Go 140 700
    Check 'where it is let go is saved' ([IO.File]::ReadAllText("$tmp\data\window.json") -match '-17788') $true
    Press-On 140 700; Move-By 0 900; Let-Go 140 700; Check 'dropped partly off the screen, it is put back on it' ([Real]::At($w.Handle)) '-17788,-19608 280x1000'
    Press-On 140 700; Move-By 0 -200; Let-Go 140 700
    Press-On 272 992; Move-By 60 -100; Check 'dragging the corner changes the size' ([Real]::At($w.Handle)) '-17788,-19808 340x900'; Let-Go 272 992
    Check 'and the page fills it' "$($w.Page.Width)x$($w.Page.Height) $((El 'frame').OffsetRectangle.Width)" '340x900 338'
    # Two quick presses, the second one as Windows sends it for a double-click.
    $p.ClockShift = [TimeSpan]::FromMinutes(1); Press-On 332 892; $script:down = $false; [Real]::Mouse($engine, 0x202, 332, 892); Quiet 60; $script:down = $true; [Real]::Mouse($engine, 0x203, 332, 892); Quiet 60; Let-Go 332 892
    Check 'a double-click on the corner: the starting size' ([Real]::At($w.Handle)).Split(' ')[1] '280x1000'
    $box = (El 'pause'); $x = $box.OffsetRectangle.Left + 8; $y = $box.OffsetRectangle.Top + 8; $up = $box.OffsetParent; while ($up) { $x += $up.OffsetRectangle.Left; $y += $up.OffsetRectangle.Top; $up = $up.OffsetParent }
    foreach ($m in 0x201, 0x202, 0x203, 0x202) { [Real]::Mouse($engine, $m, $x, $y); Quiet 40 }; Check 'two quick presses on Pause: paused, and not any more' $p.IsPaused $false
    [Real]::Mouse($engine, 0x201, $x, $y); [Real]::Mouse($engine, 0x202, $x, $y); Quiet 80; Check 'one press pauses' $p.IsPaused $true; [void]$p.Pause($false)
    $script:opened = 0; $p.OwnMenu = { $script:opened++ }; [Real]::Mouse($engine, 0x204, 140, 700); [Real]::Mouse($engine, 0x205, 140, 700); Pump { $script:opened } 3; Check 'a right-click on an empty part opens the panel''s menu' $script:opened 1
    $script:offered = $null; $script:choose = ''; [Real]::Mouse($engine, 0x204, 100, 100); [Real]::Mouse($engine, 0x205, 100, 100); Pump { $script:offered } 3; Check 'and on a clip, the clip''s' "$($script:offered -like 'Open,*') $($script:opened)" 'True 1'

    # Typing. The window never has the keyboard here, so the keys go straight to the page, as Windows would send them.
    [void]$w.Page.Document.InvokeScript('eval', @('document.getElementById("q").focus()'))
    foreach ($c in 'made'.ToCharArray()) { [Real]::Key($engine, [int][char]::ToUpper($c)); Quiet 40 }; Quiet
    Check 'typing in the search box' "$($w.Page.Document.InvokeScript('eval', @('document.getElementById("q").value'))) $(Rows-Shown)" 'made 1'
    [Real]::Key($engine, 0x5A); Quiet; Check 'finds what matches' (Rows-Shown) 0
    [Real]::Key($engine, 8); Quiet; Check 'Backspace' "$($w.Page.Document.InvokeScript('eval', @('document.getElementById("q").value')))" 'made'
    [Real]::Key($engine, 0x74); Quiet; Check 'F5 does not load the page again' "$($w.Page.Document.InvokeScript('eval', @('document.getElementById("q").value')))" 'made'
    [Real]::Key($engine, 0x1B); Quiet; Check 'Esc clears it' "[$($w.Page.Document.InvokeScript('eval', @('document.getElementById("q").value')))] $(Rows-Shown)" '[] 1'

    # Lock
    $menu = New-Object ClipboardPanel.PanelMenu $w, $setup, { $script:left = $true }
    function Choose([string]$Words) { $script:want = $Words; $menu.Pick = { param($items, $ticked) $script:list = (0..($items.Count - 1) | ForEach-Object { $(if ($ticked[$_]) { '*' }) + $items[$_] }) -join ','; [Array]::IndexOf($items, $script:want) }; $menu.Open(); Quiet; $script:list }
    Check 'the menu' (Choose 'nothing') 'Settings...,-,Lock position and size,Always on top,Pause,Start with Windows,-,Hide,Exit'
    $was = [Real]::At($w.Handle); [void](Choose 'Lock position and size'); Check 'locked, and it says so' "$($w.Locked) $((Choose 'nothing') -like '*,`*Lock position and size,*')" 'True True'
    Press-On 140 700; Move-By -300 -50; Let-Go 140 700; Check 'dragging an empty part' ([Real]::At($w.Handle)) $was
    foreach ($edge in @(277, 400), @(140, 993), @(272, 992)) { Press-On $edge[0] $edge[1]; Move-By 80 -80; Let-Go $edge[0] $edge[1]; Check "dragging at $($edge -join ',')" ([Real]::At($w.Handle)) $was }
    Check 'the corner isn''t shown' ((El 'corner').Style -match 'none') $true
    $script:written = $null; $p.ClockShift = [TimeSpan]::FromMinutes(2); Press-On 100 100; Let-Go 100 100; Pump { $script:written }; Check 'a clip can still be copied' ([bool]$script:written) $true
    $script:screens = [Drawing.Rectangle[]](, $side); $w.Settle(); Quiet; Check 'its screen is gone: it moves to one that is there' ([Real]::At($w.Handle)) '-20360,-19960 280x1000'
    $script:screens = [Drawing.Rectangle[]]($main, $side); $w.Settle(); Quiet; Check 'and back when the screen is' ([Real]::At($w.Handle)) $was

    # Always on top
    [void](Choose 'Always on top'); Check 'on top, with its picture window' "$($w.OnTop) $([Real]::OnTop($w.Handle)) $([Real]::OnTop($w.Picture.Handle)) $((Choose 'nothing') -like '*,`*Always on top,*')" 'True True True True'

    # See-through
    Check 'solid: the page shows, and the picture doesn''t' "$([Real]::Alpha($w.Handle)) $([Real]::Shows($w.Picture.Handle))" '255 False'
    [void]$p.SaveSettings('{"style":{"clear":50}}'); Pump { [Real]::Alpha($w.Handle) -eq 1 }; Check 'see-through: the picture shows, and the page only takes the mouse' "$([Real]::Alpha($w.Handle)) $([Real]::Shows($w.Picture.Handle)) $([Real]::At($w.Picture.Handle) -eq [Real]::At($w.Handle))" '1 True True'
    Check 'still on top' "$([Real]::OnTop($w.Handle)) $([Real]::OnTop($w.Picture.Handle))" 'True True'
    Check 'the page is in front of its picture' ([Real]::Under(($w.Left + 140), ($w.Top + 700)) -eq $w.Handle) $true
    [void]$p.SaveSettings('{"style":{"solidOnHover":false}}'); $script:over = $true; Quiet; $w.Locked = $false; Quiet; $was = [Real]::At($w.Handle)
    Press-On 140 700; Move-By -40 -30; Check 'moved while see-through, both move' "$([Real]::At($w.Handle) -ne $was) $([Real]::At($w.Picture.Handle) -eq [Real]::At($w.Handle)) $([Real]::Alpha($w.Handle))" 'True True 1'; Let-Go 140 700
    Press-On 272 992; Move-By 50 -60; Check 'solid while it''s resized' "$([Real]::Alpha($w.Handle)) $([Real]::Shows($w.Picture.Handle))" '255 False'; Let-Go 272 992
    Pump { [Real]::Alpha($w.Handle) -eq 1 }; Check 'then see-through again, in the new size' "$([Real]::At($w.Picture.Handle) -eq [Real]::At($w.Handle)) $([Real]::At($w.Handle).Split(' ')[1])" 'True 330x940'

    # Hide and show
    [void](Choose 'Hide'); Check 'hidden, both windows' "$([Real]::Shows($w.Handle)) $([Real]::Shows($w.Picture.Handle))" 'False False'
    $script:incoming = & Data @{ UnicodeText = 'while hidden' }; $p.Recorder.Changed(); Pump { (Rows-Shown) -eq 2 }; Quiet; Check 'it goes on recording, and stays hidden' "$(Rows-Shown) $([Real]::Shows($w.Handle)) $([Real]::Shows($w.Picture.Handle))" '2 False False'
    Check 'the menu offers Show' ((Choose 'Show') -like '*,Show,Exit') $true; Check 'and it''s back' "$([Real]::Shows($w.Handle)) $([Real]::OnTop($w.Handle))" 'True True'
    [void](Choose 'Always on top'); $w.HidePanel(); [void]$p.BringToFront.Invoke($w.Handle); Quiet; Check 'the shortcut shows it too, and it isn''t left on top' "$([Real]::Shows($w.Handle)) $([Real]::OnTop($w.Handle)) $([Real]::OnTop($w.Picture.Handle))" 'True False False'
    [void](Choose 'Pause'); Check 'Pause' "$($p.IsPaused) $((Choose 'nothing') -like '*,`*Pause,*')" 'True True'
    [void](Choose 'Start with Windows'); Check 'Start with Windows' "$($setup.StartsWithWindows) $((Choose 'nothing') -like '*,`*Start with Windows,*')" 'True True'; [void](Choose 'Start with Windows'); Check 'and off' $setup.StartsWithWindows $false
    [void](Choose 'Exit'); Check 'Exit' $script:left $true

    # Dropped in
    [void]$p.Pause($false); $n = (View $p).arrivals; $said = [Real]::Drop($engine, 'dropped words', '', ($w.Left + 100), ($w.Top + 400))
    Pump { (View $p).arrivals -gt $n }; Check 'words dropped on it are kept, as a copy' "$said $((View $p).rows[0].title)" '0 111 dropped words'
    $n = (View $p).arrivals; [IO.File]::WriteAllText("$tmp\made up.txt", 'x'); $said = [Real]::Drop($engine, '', "$tmp\made up.txt", ($w.Left + 100), ($w.Top + 400))
    Pump { (View $p).arrivals -gt $n }; Check 'and so are files' "$said $((View $p 'files').rows[0].title)" '0 111 made up.txt'

    # Settings
    [void]$p.SaveSettings('{"style":{"clear":0}}'); [void](Choose 'Settings...'); $sw = $w.SettingsNow
    function In-Settings([string]$Code) { $sw.Page.Document.InvokeScript('eval', @($Code)) }
    function Wait-Settings { Pump { $sw.Page.ReadyState -eq 'Complete' -and (In-Settings 'document.getElementById("clips").value') }; Quiet 250 }
    Wait-Settings; $r1 = $w.Bounds; $r2 = $sw.Bounds; Check 'Settings opens beside the panel, on its screen' "$($r1.IntersectsWith($r2)) $($r2.Top -eq $r1.Top) $($script:main.Contains($r2))" 'False True True'
    Check 'with what is saved, and room for the whole page' "$(In-Settings 'document.getElementById("clips").value') $($sw.Page.Width)x$($sw.Page.Height)" '500 300x400'
    if ($Picture) { $all = New-Object Drawing.Bitmap $sw.Width, $sw.Height; $sw.DrawToBitmap($all, (New-Object Drawing.Rectangle 0, 0, $sw.Width, $sw.Height)); $part = $Picture -replace '\.png$', '-part.png'; [PageView]::Save($sw.Page.Document.DomDocument, 300, 400, $part); $b = New-Object Drawing.Bitmap $part; $g = [Drawing.Graphics]::FromImage($all); $q = $sw.PointToScreen((At 0 0)); $g.DrawImage($b, $q.X - $sw.Left, $q.Y - $sw.Top); $g.Dispose(); $b.Dispose(); [IO.File]::Delete($part); $all.Save(($Picture -replace '\.png$', '-window.png')); $all.Dispose() }
    Check 'and not on top when the panel isn''t' "$([Real]::OnTop($w.Handle)) $([Real]::OnTop($sw.Handle))" 'False False'
    [void](Choose 'Settings...'); Check 'only one of them' ([object]::ReferenceEquals($sw, $w.SettingsNow)) $true
    [void](In-Settings 'document.getElementById("auto").checked = false; document.getElementById("size").value = "14"; document.getElementById("clips").value = "321"'); Quiet
    Check 'the look shows on the panel at once' ($p.Appearance() | ConvertFrom-Json).fontSize 14
    $sw.Close(); Quiet; Check 'closed with its x: everything is as it was' "$(($p.Appearance() | ConvertFrom-Json).fontSize) $(($p.ReadSettings() | ConvertFrom-Json).mostClips) $($null -eq $w.SettingsNow)" '10 500 True'
    $w.OnTop = $true; $w.OpenSettings(); $sw = $w.SettingsNow; Check 'over a panel that''s on top' "$([Real]::OnTop($w.Handle)) $([Real]::OnTop($sw.Handle))" 'True True'; $w.OnTop = $false; Wait-Settings; [void](In-Settings 'document.getElementById("clips").value = "321"; document.getElementById("size").value = "12"'); Quiet; $sw.Accept(); Quiet
    Check 'OK saves' "$(($p.ReadSettings() | ConvertFrom-Json).mostClips) $(($p.ReadSettings() | ConvertFrom-Json).style.fontSize) $($null -eq $w.SettingsNow)" '321 12 True'
    $w.OpenSettings(); $sw = $w.SettingsNow; Wait-Settings; foreach ($i in 1..11) { SendText $p "extra $i" }; [void](In-Settings 'document.getElementById("clips").value = "10"'); $sw.Accept(); Quiet
    Check 'OK before the warning was seen: it stays open and shows it' "$($w.SettingsNow -eq $sw) $((In-Settings 'document.getElementById("warn").innerText') -like 'Saving this will clear * now.')" 'True True'
    $engine2 = $sw.Page.Engine; [Real]::Key($engine2, 0x1B); Quiet; Check 'Esc is Cancel' "$($null -eq $w.SettingsNow) $(($p.ReadSettings() | ConvertFrom-Json).mostClips)" 'True 321'
    $w.OpenSettings(); $sw = $w.SettingsNow; Wait-Settings; $engine2 = $sw.Page.Engine; [void](In-Settings 'document.getElementById("keys").focus()'); Quiet; [Real]::Key($engine2, 0x77); Quiet
    Check 'a function key alone can''t be the shortcut, and it says why' (In-Settings 'document.getElementById("said").innerText') 'Use Ctrl or Alt with another key.'
    [Real]::Hold(@(0x11, 0x10)); [Real]::Key($engine2, 0x4E); Quiet; [Real]::Hold(@())
    Check 'Ctrl + Shift + N can, and opens no browser window' "$(In-Settings 'document.getElementById("keys").value')" 'Ctrl + Shift + N'
    [Real]::Key($engine2, 0x0D); Quiet; Check 'Enter in that box is not OK' ($w.SettingsNow -eq $sw) $true
    [void](In-Settings 'document.getElementById("days").focus()'); Quiet; [Real]::Key($engine2, 0x0D); Quiet; Check 'and anywhere else it is' "$($null -eq $w.SettingsNow) $(($p.ReadSettings() | ConvertFrom-Json).shortcut)" 'True Ctrl + Shift + N'

    # Closed and opened again
    $w.Locked = $true; $w.OnTop = $true; $was = [Real]::At($w.Handle); $w.Close(); Check 'closing saves and lets go' "$(Test-Path "$tmp\data\list.dat") $(Test-Path "$tmp\data\panel.lock")" 'True False'; $w.Dispose()
    $w = New-Window; $p = $w.Panel; $w.Open(); Pump { $w.Page.ReadyState -eq 'Complete' -and (Test-Path "$tmp\data\panel.lock") }; Quiet
    Check 'opened again: same place and size, locked and on top' "$([Real]::At($w.Handle) -eq $was) $($w.Locked) $($p.Locked()) $([Real]::OnTop($w.Handle))" 'True True True True'
    # Windows shuts down, with Settings open, the panel hidden and a copy only just made
    $w.OpenSettings(); $sw = $w.SettingsNow; Wait-Settings; [void](In-Settings 'document.getElementById("size").value = "19"'); $w.HidePanel(); $script:incoming = & Data @{ UnicodeText = 'the last copy' }; $p.Recorder.Changed(); Pump { (Titles2 $p) -like '*the last copy*' }
    $may = [Real]::Shutdown($w.Handle); Check 'signing out: it allows it, and has saved and let go by the time it answers' "$may $(Test-Path "$tmp\data\panel.lock")" '1 False'; $w.Dispose()
    $w = New-Window; $p = $w.Panel; $w.Open(); Pump { $w.Page.ReadyState -eq 'Complete' -and (Test-Path "$tmp\data\panel.lock") }; Quiet
    Check 'the last copy is there, and settings that were not OK''d are not' "$((Titles2 $p) -like '*the last copy*') $(($p.ReadSettings() | ConvertFrom-Json).style.fontSize)" 'True 12'
    $w.Dispose(); $w = $null; Check 'cut off without closing, it still saves and lets go' (Test-Path "$tmp\data\panel.lock") $false
    Check 'no picture of the clips was written anywhere' (@(Get-ChildItem $tmp -Recurse -Filter 'see-*').Count) 0
}
catch { "FAIL  window: stopped by an error: $_ $($_.InvocationInfo.PositionMessage)"; $failed++ }
finally {
    if ($w) { $w.Dispose() }
    if ($key) { [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($key, $false) }
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failed) { "$failed failed, $passed passed"; exit 1 }
"All $passed passed"
