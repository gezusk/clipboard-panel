# Made-up clips and copies shared by the tests.
function NewClip([string]$Title, [string]$Look = 'Text') {
    $c = New-Object ClipboardPanel.Clip
    $c.Id = [ClipboardPanel.Clip]::NewId(); $c.Look = $Look; $c.Tab = [ClipboardPanel.Rules]::TabOf($Look)
    $c.Title = $Title; $c.Hash = "hash of $Title $Look"; $c.Bytes = 10
    $c
}
function NewPayload([string]$Text) { $p = New-Object ClipboardPanel.Payload; $p.Formats['text'] = [Text.Encoding]::Unicode.GetBytes($Text); $p }
function TextOf($Payload) { [Text.Encoding]::Unicode.GetString($Payload.Formats['text']) }
function StateOf($Clips) { $s = New-Object ClipboardPanel.State; foreach ($c in $Clips) { $s.Clips.Add($c) }; $s }
function Data([hashtable]$Formats) {
    $d = New-Object System.Windows.Forms.DataObject
    foreach ($k in $Formats.Keys) { $d.SetData($k, $false, $Formats[$k]) }
    , $d
}
function Raw([byte[]]$Bytes) { , (New-Object IO.MemoryStream (, $Bytes)) }
function Ascii([string]$s) { , [Text.Encoding]::UTF8.GetBytes($s) }
function PngSize($Bytes) { $s = New-Object IO.MemoryStream (, [byte[]]$Bytes); $i = [Drawing.Image]::FromStream($s); "$($i.Width)x$($i.Height)"; $i.Dispose() }
function Colored([int]$W, [int]$H) { $b = New-Object Drawing.Bitmap $W, $H; $g = [Drawing.Graphics]::FromImage($b); $g.Clear([Drawing.Color]::Teal); $g.FillRectangle([Drawing.Brushes]::Orange, 0, 0, [int]($W / 2), [int]($H / 2)); $g.Dispose(); , $b }

# Stand-ins for everything that would open a program, a window or a real drag. They only write down what was asked.
# They're compiled because the helper calls some of them from its own threads, where a script block can't run.
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System; using System.Collections.Concurrent; using System.Threading;
public static class Notes {
    public static ConcurrentQueue<string> All = new ConcurrentQueue<string>();
    public static volatile int SlowMs; public static volatile string Missing = ""; public static int Looks;
    public static Action<string> Run = s => All.Enqueue("run " + s), Show = s => All.Enqueue("show " + s), Ask = s => All.Enqueue("ask " + s);
    public static Action<string, string> With = (p, s) => All.Enqueue("with " + p + " " + s);
    public static Func<string, bool> There = p => {
        Interlocked.Increment(ref Looks); if (SlowMs > 0) Thread.Sleep(SlowMs);
        return p != Missing && (System.IO.File.Exists(p) || System.IO.Directory.Exists(p) || p.StartsWith(@"C:\made up\"));
    };
}
'@
function Noted { [Notes]::All.ToArray() -join '|' }
function Clear-Noted { $n = ''; while ([Notes]::All.TryDequeue([ref]$n)) { } }
function Standing-In($Opener) { $Opener.Run = [Notes]::Run; $Opener.ShowInExplorer = [Notes]::Show; $Opener.AskProgram = [Notes]::Ask; $Opener.RunWith = [Notes]::With; $Opener.There = [Notes]::There }

function ReadCopy($d, [string]$From = 'notepad') {
    $c = [ClipboardPanel.Recorder]::Read([System.Windows.Forms.IDataObject]$d, $From, $false)
    if ("$($c.Skip)" -eq 'None') { [ClipboardPanel.Recorder]::Finish($c) }
    $c
}
function Pump([scriptblock]$Until, [int]$Seconds = 8) {
    $t = [Diagnostics.Stopwatch]::StartNew()
    while (-not (& $Until) -and $t.Elapsed.TotalSeconds -lt $Seconds) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 }
}
$script:incoming = $null; $script:written = $null; $script:reads = 0; $script:offered = $null; $script:grayed = ''; $script:choose = ''; $script:question = $null; $script:answer = -1; $script:asked = ''; $script:typed = $null
$script:down = $false; $script:at = New-Object Drawing.Point 100, 100; $script:dragged = $null; $script:duringDrag = $null
$script:copiedFrom = ''; $script:toFront = $null; $script:inFront = [IntPtr]::Zero; $script:keysPressed = 0
$nothing = New-Object IO.MemoryStream
[ClipboardPanel.ClipFont]::GetReady()
# A panel with a stand-in clipboard, mouse, menus and programs.
Add-Type -Namespace T3 -Name M -MemberDefinition '[DllImport("user32.dll")] public static extern int GetMenuItemCount(IntPtr m); [DllImport("user32.dll")] public static extern uint GetMenuItemID(IntPtr m, int i); [DllImport("user32.dll")] public static extern uint GetMenuState(IntPtr m, uint i, uint f); [DllImport("user32.dll")] public static extern IntPtr GetSubMenu(IntPtr m, int i); [DllImport("user32.dll")] public static extern bool DestroyMenu(IntPtr m); [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetMenuString(IntPtr m, uint i, System.Text.StringBuilder s, int n, uint f);'
# Reads a menu without showing it: each choice's number and words, "-" before a gray one, and a submenu's choices in brackets.
function ReadMenu([IntPtr]$Menu) {
    (0..([T3.M]::GetMenuItemCount($Menu) - 1) | ForEach-Object {
        $state = [T3.M]::GetMenuState($Menu, $_, 0x400); $s = New-Object Text.StringBuilder 200; [void][T3.M]::GetMenuString($Menu, $_, $s, 200, 0x400); $inner = [T3.M]::GetSubMenu($Menu, $_)
        if ($inner -ne [IntPtr]::Zero) { "$(if ($state -band 1) { '-' })$s[$(ReadMenu $inner)]" } elseif ($state -band 0x800) { 'line' } else { "$(if ($state -band 1) { '-' })$([T3.M]::GetMenuItemID($Menu, $_)) $s" }
    }) -join ','
}
function MenuOf([string]$Title, [string[]]$Items, [bool[]]$Gray) { $m = [ClipboardPanel.PopupMenu]::Make($Title, $Items, $Gray); try { ReadMenu $m } finally { [void][T3.M]::DestroyMenu($m) } }
function NewPanel {
    $p = New-Object ClipboardPanel.Panel
    $p.Recorder.Listen = { param($changed, $front) $script:toFront = $front; $nothing }
    $p.Hotkey.Register = { $true }; $p.Hotkey.Unregister = { }; $p.BringToFront = { $true }; $p.InFrontNow = { $script:inFront }
    $p.Paster.PressCtrlV = { $script:keysPressed++ }; $p.Paster.BringBack = { $true }; $p.Paster.InFront = { [IntPtr]::Zero }; $p.Paster.EnterDown = { $false }; $p.Paster.RunsAsAdministrator = { $false }
    $p.PickFromMenu = { param($title, $items, $gray)
        if ($title) { $script:question = "$title $($items -join ',')"; return $script:answer }
        $script:grayed = @(for ($i = 0; $i -lt $items.Count; $i++) { if ($gray -and $gray[$i]) { $items[$i] } }) -join ','
        $script:offered = $items -join ','; [Array]::IndexOf($items, $script:choose)
    }
    $p.Recorder.CopiedFrom = { $script:copiedFrom }
    $p.Recorder.ReadClipboard = { $script:reads++; if ($script:incoming -eq 'busy') { throw 'busy' }; $script:incoming }
    $p.Recorder.WriteClipboard = { param($d) if ($script:incoming -eq 'busy') { throw 'busy' }; $script:written = $d }
    $p.Pointer = { $script:at }; $p.LeftDown = { $script:down }
    $p.DoDrag = { param($d) $script:dragged = $d; if ($script:duringDrag) { & $script:duringDrag }; $true }
    $p.AskText = { param($title, $label, $now) $script:asked = "$title/$label/$now"; if ($null -eq $script:typed) { [NullString]::Value } else { $script:typed } }
    $p.RoomFor = { New-Object Drawing.Rectangle 0, 0, 5120, 1392 }; $p.GadgetFolder = ''
    Standing-In $p.Opener
    $p
}
function View($P, [string]$Tab = 'text', [int]$First = 0, [int]$Count = 60) { $P.View($Tab, $First, $Count) | ConvertFrom-Json }
# Waits for the clip or a notice. The version alone isn't enough, because it also changes when a copied clip stops flashing.
function Send($P, $Data) { $was = View $P; $script:incoming = $Data; $P.Recorder.Changed(); Pump { $is = View $P; $is.arrivals -ne $was.arrivals -or ($is.notice -and $is.notice -ne $was.notice) } }
function SendText($P, [string]$Text) { Send $P (Data @{ UnicodeText = $Text }) }
function Titles2($P, [string]$Tab = 'text') { ((View $P $Tab).rows | ForEach-Object title) -join ',' }
function IsError($Json) { [bool]($Json | ConvertFrom-Json).error }
function At([int]$X, [int]$Y) { New-Object Drawing.Point $X, $Y }
