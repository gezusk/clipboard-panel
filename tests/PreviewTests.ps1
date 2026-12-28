'== What a preview shows'
$PV = [ClipboardPanel.Preview]
$Rec = [ClipboardPanel.Recorder]
function Shown($Formats) { $c = ReadCopy (Data $Formats); $PV::Contents($c.Clip, $c.Payload) }
function Area($X, $Y, $W, $H) { New-Object Drawing.Rectangle $X, $Y, $W, $H }
$long = 'Please stop by the front office before you leave today, because the new key cards have arrived.'
Check 'a long clip' (Shown @{ UnicodeText = $long }).Text $long
Check 'a short one that already fits' ($null -eq (Shown @{ UnicodeText = '  192.0.2.25 ' })) $true
Check 'a short one with two lines' (Shown @{ UnicodeText = "one`r`n`ttwo" }).Text "one`n`ttwo"
$t = (Shown @{ UnicodeText = 'x' * 1999 + [char]::ConvertFromUtf32(0x1F5A8) + 'y' }).Text; Check 'at most 2,000 characters, and no half characters' "$($t.Length) $($t[1998]) $([int]$t[1999])" '2000 x 8230'
Check 'exactly 2,000' (Shown @{ UnicodeText = 'x' * 2000 }).Text.Length 2000
Check 'odd characters are left out' (Shown @{ UnicodeText = "a$([char]0)b$([char]7)`nc" }).Text "ab`nc"
$c = Shown @{ UnicodeText = $long; 'Rich Text Format' = (Raw (Ascii '{\rtf1{\fonttbl{\f0 Consolas;}}\f0\b x}')) }; Check 'in its own font' "$($c.Font) $($c.Bold) $($c.Italic)" 'Consolas True False'
function PicSize($s) { "$($s.Image.Width)x$($s.Image.Height)" }
Check 'a large picture, at most 640 x 480' "$(PicSize (Shown @{ Bitmap = (Colored 2000 1000) })) $(PicSize (Shown @{ Bitmap = (Colored 500 1000) }))" '640x320 240x480'
Check 'never enlarged' (PicSize (Shown @{ Bitmap = (Colored 300 200) })) '300x200'
Check 'a picture already shown whole' ($null -eq (Shown @{ Bitmap = (Colored 100 50) })) $true
Check 'one file: its full location' (Shown @{ FileDrop = [string[]]('C:\made up\Room list.xlsx') }).Text 'C:\made up\Room list.xlsx'
$x = (Shown @{ FileDrop = [string[]](1..25 | ForEach-Object { "C:\made up\$_.pdf" }) }).Text -split "`n"
Check '25 files' "$($x.Count) $($x[19]) / $($x[20])" '21 C:\made up\20.pdf / and 5 more'
$photo = "$(NewFolder).png"; [void](New-Item -ItemType Directory $root -Force); $b = Colored 1000 500; $b.Save($photo); $b.Dispose()
$x = Shown @{ FileDrop = [string[]]($photo) }; Check 'a picture file: the picture and where it is' "$(PicSize $x) $($x.Text -eq $photo)" '640x320 True'
Check 'a password-like clip' ($null -eq (Shown @{ UnicodeText = 'Tr0ub4dor&3' + 'aB3$' * 12 })) $true

'== Where it goes'
$screen = Area 0 0 1920 1040
function Placed($Panel, $Y, $W, $H, $Screen = $screen) { $r = $PV::Place($Panel, $Y, (New-Object Drawing.Size $W, $H), $Screen); "$($r.X),$($r.Y)" }
Check 'panel at the right edge: to its left, level with the clip' (Placed (Area 1640 20 280 1000) 300 400 200) '1232,280'
Check 'panel at the left edge: to its right' (Placed (Area 0 20 280 1000) 300 400 200) '288,280'
Check 'near the bottom: still all on the screen' (Placed (Area 0 20 280 1000) 1000 400 200) '288,840'
Check 'near the top' (Placed (Area 0 0 280 1000) 5 400 200) '288,0'
Check 'on a second screen to the left' (Placed (Area -280 0 280 1000) 300 400 200 (Area -1920 0 1920 1040)) '-688,280'

'== When it opens and closes'
# On a made-up screen far outside the real ones, so nothing appears on the desktop.
$folder = NewFolder; $p = NewPanel; $script:anyButton = $false; $script:inPanel = At -19900 -19700; $script:outside = At -19000 -19700; $script:at = $script:inPanel
$p.Preview.PanelAt = { param($q) Area -20000 -20000 280 1000 }; $p.Preview.ScreenAt = { param($q) Area -20000 -20000 1920 1040 }; $p.Preview.Pressed = { $script:anyButton }
[void]$p.Start($folder); SendText $p $long; SendText $p "$long Thanks."; SendText $p 'short'; Send $p (Data @{ Bitmap = (Colored 2000 1000) }); $rows = (View $p).rows; $id = $rows[1].id; $id2 = $rows[2].id
function Open-It([string]$Id = $id) { $script:at = $script:inPanel; [void]$p.Hover($Id); Pump { $p.Preview.Showing } 3; $p.Preview.Showing }
Add-Type -Namespace T2 -Name U -MemberDefinition '[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow(); [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr w, int i); [DllImport("user32.dll")] public static extern IntPtr GetFocus();'
$front = [T2.U]::GetForegroundWindow(); $t = [Diagnostics.Stopwatch]::StartNew()
Check 'it opens' (Open-It) $true
Check "after half a second (took $($t.ElapsedMilliseconds) ms)" ($t.ElapsedMilliseconds -ge 480 -and $t.ElapsedMilliseconds -lt 1100) $true
$style = [T2.U]::GetWindowLong($p.Preview.Window, -20)
Check 'it never takes the keyboard, and clicks pass through it' (($style -band 0x08000000) -ne 0 -and ($style -band 0x20) -ne 0 -and ($style -band 0x80000) -ne 0 -and ($style -band 0x8) -ne 0) $true
Check 'it did not become the window in use' ([T2.U]::GetForegroundWindow() -ne $p.Preview.Window) $true
Check 'in the panel''s colors' ([ClipboardPanel.Palette]::Hex($p.Preview.Colors.Invoke().Ink)) '#ffffff'
Check 'it is beside the panel' ($p.Preview.Area.Left -ge -19720 -and $p.Preview.Area.Width -gt 100) $true
[void]$p.Hover(''); Check 'leaving the clip closes it' $p.Preview.Showing $false
$clock = [Diagnostics.Stopwatch]::StartNew(); [void]$p.Hover($id); Pump { $clock.ElapsedMilliseconds -gt 300 } 1; [void]$p.Hover($id2); Pump { $clock.ElapsedMilliseconds -gt 700 } 1
Check 'moving to another clip starts the wait again' $p.Preview.Showing $false
Pump { $p.Preview.Showing } 2; Check 'then that one shows' $p.Preview.Showing $true
$script:at = $script:outside; $t.Restart(); Pump { -not $p.Preview.Showing } 2; Check "it closes when the pointer leaves the panel, even if the page never says so ($($t.ElapsedMilliseconds) ms, under 200)" ($t.ElapsedMilliseconds -lt 200) $true
$script:at = $script:inPanel; Pump { $p.Preview.Showing } 1; Check 'and stays closed' $p.Preview.Showing $false
foreach ($way in 'press', 'menu', 'middle-click', 'any button', 'stop') {
    [void]$p.Hover(''); $ok = Open-It $id2
    if ($way -eq 'press') { $script:down = $true; [void]$p.Press($id2, 'row'); $now1 = $p.Preview.Showing; $script:down = $false; Pump { $false } 0 }
    if ($way -eq 'menu') { [void]$p.Menu($id2); $now1 = $p.Preview.Showing; Pump { $false } 1 }
    if ($way -eq 'middle-click') { $extra = $id; [void]$p.Delete($extra); $now1 = $p.Preview.Showing }
    if ($way -eq 'any button') { $script:anyButton = $true; Pump { -not $p.Preview.Showing } 1; $script:anyButton = $false; $now1 = $p.Preview.Showing }
    if ($way -eq 'stop') { $p.Stop(); $now1 = $p.Preview.Showing }
    Check "$way closes it" "$ok $now1" 'True False'
}
$p = NewPanel; $script:at = $script:inPanel; $p.Preview.PanelAt = { param($q) Area -20000 -20000 280 1000 }; $p.Preview.ScreenAt = { param($q) Area -20000 -20000 1920 1040 }; $p.Preview.Pressed = { $false }; [void]$p.Start($folder)
Check 'a picture' (Open-It (View $p 'media').rows[0].id) $true
Check 'at its size, with a border' "$($p.Preview.Area.Width)x$($p.Preview.Area.Height)" '660x340'
foreach ($none in @('a short clip', ((View $p).rows | Where-Object title -eq 'short').id), @('a clip that is gone', 'nope')) { [void]$p.Hover($none[1]); Pump { $p.Preview.Showing } 1; Check "nothing for $($none[0])" "$($p.Preview.Showing) $((View $p).notice)" 'False ' }
$p.Preview.PanelAt = { param($q) Area -20000 -20000 1900 1000 }; [void]$p.Hover(''); [void]$p.Hover((View $p 'media').rows[0].id); Pump { $p.Preview.Showing } 1; Check 'nothing when there is no room beside the panel' $p.Preview.Showing $false
$p.Preview.PanelAt = { param($q) Area -20000 -20000 1500 1000 }; [void]$p.Hover(''); [void](Open-It (View $p 'media').rows[0].id); Check 'smaller when there is little room' ($p.Preview.Area.Right -le -18080 -and $p.Preview.Showing) $true
$p.Stop()
