'== See-through: mixing'
$ST = [ClipboardPanel.SeeThrough]
# Made-up drawings of 6 by 5 pixels: what's drawn on black, on white, and the panel behind. Each is blue, green, red, alpha.
function Flat($W, $H, [byte[]]$Pixel) { $a = New-Object byte[] ($W * $H * 4); for ($i = 0; $i -lt $a.Length; $i++) { $a[$i] = $Pixel[$i % 4] }; , $a }
function Put([byte[]]$A, $X, $Y, [byte[]]$Pixel) { [Array]::Copy($Pixel, 0, $A, ($Y * 6 + $X) * 4, 4) }
function Mixed([int]$Clear, $Bar = (New-Object Drawing.Rectangle 0, 0, 0, 0)) { , $ST::Mix($black, $white, $under, (New-Object Drawing.Size 6, 5), $Clear, $Bar, ([Drawing.ColorTranslator]::FromHtml('#0A141E'))) }
function Px([byte[]]$A, $X, $Y) { $i = ($Y * 6 + $X) * 4; "$($A[$i + 2]),$($A[$i + 1]),$($A[$i]) $($A[$i + 3])" }
$black = Flat 6 5 (0, 0, 0, 255); $white = Flat 6 5 (255, 255, 255, 255); $under = Flat 6 5 (45, 37, 29, 255)   # nothing drawn, on the starting color
Put $black 1 1 (60, 182, 242, 255); Put $white 1 1 (60, 182, 242, 255)   # solid
Put $black 2 1 (100, 100, 100, 255); Put $white 2 1 (228, 228, 228, 255)   # half: a smooth edge of (200, 200, 200)
foreach ($y in 1, 2) { Put $black 3 $y (30, 20, 10, 255); Put $white 3 $y (30, 20, 10, 255) }   # the color behind a scroll bar
Put $under 0 0 (0, 0, 0, 0)
$m = Mixed 50
Check 'the background fades' (Px $m 1 1) '29,37,45 128'
Check 'what is drawn stays solid' (Px $m 2 2) '242,182,60 255'   # one pixel in, like the page
$e = (Px $m 3 2) -split '[ ,]'; Check 'smooth edges lie over the faded background' "$([Math]::Abs([int]$e[3] - 191) -le 1) $([int]$e[0] -gt 135 -and [int]$e[0] -lt 150)" 'True True'
Check 'the rounded corners stay clear' (Px $m 0 0) '0,0,0 0'
Check 'at 90%' (Px (Mixed 90) 1 1) '29,37,45 26'
$m = Mixed 50 (New-Object Drawing.Rectangle 3, 2, 1, 2); Check 'behind the scroll bar it fades too' "$(Px $m 4 3) / $(Px $m 4 2)" '29,37,45 128 / 10,20,30 255'
$black = New-Object byte[] (280 * 1000 * 4); $white = New-Object byte[] (280 * 1000 * 4); $under = New-Object byte[] (280 * 1000 * 4); (New-Object Random 3).NextBytes($under)
$ms = Fastest { $null = $ST::Mix($black, $white, $under, (New-Object Drawing.Size 280, 1000), 50, (New-Object Drawing.Rectangle 0, 0, 0, 0), [Drawing.Color]::Black) }; Check "fast enough ($ms ms)" ($ms -lt 100) $true

'== See-through: when the panel is solid'
$script:over = $false; $f = NewFolder; $gadget = NewFolder; $script:shown = $null; $script:shows = 0; $script:canShow = $true
function FadePanel { $x = NewPanel; $x.PageFolder = $gadget; $x.MouseOver = { $script:over }; $x.ShowPicture = { param($pixels, $size) if ($script:canShow) { $script:shown = $pixels; $script:shownSize = $size; $script:shows++ }; $script:canShow }; $x.HidePage = { param($on) $script:hidden = $on }; $x }
function Later($P, [double]$Seconds) { $P.ClockShift = $P.ClockShift + [TimeSpan]::FromSeconds($Seconds) }
$p = FadePanel; [void]$p.Start($f)
Check 'it starts solid' $p.Fade($false) '0 0'
[void]$p.TryLook('{"style":{"clear":50}}'); Check 'see-through with the mouse away' $p.Fade($false) '50 0'
$script:over = $true; Check 'solid when the mouse comes over it' $p.Fade($false) '0 1'
$script:over = $false; Check 'for a moment after it leaves' $p.Fade($false) '0 0'; Later $p 0.4; Check 'then see-through again' $p.Fade($false) '50 0'
Check 'solid while the page says it is being used' $p.Fade($true) '0 0'
$script:seen = ''; $p.PickFromMenu = { $script:seen = $p.Fade($false); -1 }; [void]$p.PickProgram(); Pump { $script:seen }; Check 'solid while its menu is open' $script:seen '0 0'
$script:at = At 100 100; $script:down = $true; $p.RoomFor = { New-Object Drawing.Rectangle 0, 0, 1920, 1040 }; [void]$p.StartResize('corner'); Check 'solid while an edge is dragged' $p.Fade($false) '0 0'; $script:down = $false; [void]$p.PanelSize(); Check 'and not after' $p.Fade($false) '50 0'
[void]$p.TryLook('{"style":{"clear":50,"solidOnHover":false}}'); $script:over = $true; Check 'with the box unticked, the mouse changes nothing' $p.Fade($false) '50 1'
$script:at = At 200 100; $script:down = $true; [void]$p.StartResize('corner'); Check 'but an edge does' $p.Fade($false) '0 1'; $script:down = $false; [void]$p.PanelSize(); $script:over = $false
[void]$p.CancelSettings(); Check 'Cancel makes it solid' $p.Fade($false) '0 0'

'== See-through: its picture'
[void]$p.TryLook('{"style":{"clear":50}}'); Check 'nothing drawn yet: an error, not an old picture' (IsError $p.SeeThrough($false, 0, 0, 0, 0)) $true
Check 'something that is not a page' $p.Shot('words', $false) $false
$size = New-Object Drawing.Size 280, 1000
function Give([byte]$Shade) { $b = Flat 280 1000 ($Shade, $Shade, $Shade, 255); $p.Shots.Set($b, $false, $size); $p.Shots.Set($b, $true, $size) }
function See([bool]$Showing) { $n = $script:shows; $said = $p.SeeThrough($Showing, 0, 0, 0, 0); "$said $($script:shows - $n)" }
Give 90; Check 'a picture is shown' (See $false) '{} 1'
$b = $ST::Picture($script:shown, $script:shownSize); Check 'of the whole panel' "$($b.Width)x$($b.Height) $($b.GetPixel(140, 500).R) $($b.GetPixel(140, 500).A) $($b.GetPixel(140, 0).A -lt 140) $($b.GetPixel(0, 0).A)" '280x1000 90 255 True 0'; $b.Dispose()
Check 'the same again needs no new one' (See $true) '{} 0'
Check 'unless the panel was solid in between' (See $false) '{} 1'
$shades = [byte[]](1..5 | ForEach-Object { 100 + $_ }); $flats = foreach ($n in $shades) { , (Flat 280 1000 ($n, $n, $n, 255)) }; $script:n = 0; $ms = Fastest { $k = $flats[$script:n++]; $p.Shots.Set($k, $false, $size); $p.Shots.Set($k, $true, $size); $p.SeeThrough($true, 0, 0, 0, 0) }; Check "a whole new picture ($ms ms)" ($ms -lt 100) $true
Give 91; Check 'a change does' (See $true) '{} 1'
[void]$p.TryLook('{"style":{"clear":60}}'); Check 'and so does the slider' (See $true) '{} 1'
[void]$p.TryLook('{"style":{"clear":60,"background":"#334455"}}'); Check 'and a color' (See $true) '{} 1'
$script:canShow = $false; Give 92; Check 'if Windows can''t show it, that''s an error' (IsError $p.SeeThrough($true, 0, 0, 0, 0)) $true
$script:canShow = $true; Check 'and it''s tried again' (See $true) '{} 1'
$p.Cover($true); Check 'then the page can be hidden' $script:hidden $true; $p.Cover($false); Check 'and shown' $script:hidden $false
$p.Cover($true); $p.Stop(); Check 'closing shows it too' $script:hidden $false; $p.Cover($true); Check 'and it can''t be hidden after that' $script:hidden $false
Check 'no picture was written anywhere' (@(Get-ChildItem $gadget, $f -Recurse -Filter 'see-*' -ErrorAction SilentlyContinue).Count) 0
Check 'before it starts' "$($p.Fade($false)) $(IsError $p.SeeThrough($false, 0, 0, 0, 0))" '0 0 True'
$p = FadePanel; $p.ShowPicture = $null; [void]$p.Start((NewFolder)); [void]$p.TryLook('{"style":{"clear":50}}'); Give 90; Check 'no window to show it in' (IsError $p.SeeThrough($false, 0, 0, 0, 0)) $true; $p.Stop()

'== See-through: whether the mouse is over it'
# These are far off the screen and never take the keyboard.
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing @'
using System; using System.Drawing; using System.Runtime.InteropServices; using System.Windows.Forms;
public class FarWindow : Form {
    public FarWindow(int x, int y, int w, int h) { FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; StartPosition = FormStartPosition.Manual; Bounds = new Rectangle(x, y, w, h); }
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams { get { CreateParams c = base.CreateParams; c.ExStyle |= 0x08000080; return c; } }
}
'@
$frame = New-Object FarWindow -20000, -20000, 280, 1000; $sheet = New-Object FarWindow -20000, -20000, 280, 1000
function Settle { $t = [Diagnostics.Stopwatch]::StartNew(); while ($t.ElapsedMilliseconds -lt 250) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 } }
try {
    $frame.Show(); $sheet.Show($frame); Settle
    $p = NewPanel; [void]$p.Start((NewFolder)); $p.GetType().GetField('window', 'NonPublic,Instance').SetValue($p, $sheet.Handle); [void]$p.TryLook('{"style":{"clear":50}}')
    function Mouse-At($X, $Y) { $script:at = At $X $Y; Later $p 1; $p.Fade($false) }
    Check 'over the panel' (Mouse-At -19950 -19500) '0 1'
    Check 'beside it' (Mouse-At -19695 -19500) '50 0'
    $cover = New-Object FarWindow -19980, -19600, 200, 200; $cover.Show($frame); Settle
    Check 'over another window that covers it' (Mouse-At -19950 -19500) '50 0'; $cover.Dispose(); Settle
    Check 'and once that is gone' (Mouse-At -19950 -19500) '0 1'; $p.Stop()
}
finally { $sheet.Dispose(); $frame.Dispose() }
