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
Check 'what is drawn stays solid' (Px $m 2 2) '242,182,60 254'   # one pixel in, like the page
$e = (Px $m 3 2) -split '[ ,]'; Check 'smooth edges lie over the faded background' "$([Math]::Abs([int]$e[3] - 191) -le 1) $([int]$e[0] -gt 135 -and [int]$e[0] -lt 150)" 'True True'
Check 'the rounded corners stay clear' (Px $m 0 0) '0,0,0 0'
Check 'at 90%' (Px (Mixed 90) 1 1) '29,37,45 26'
$m = Mixed 50 (New-Object Drawing.Rectangle 3, 2, 1, 2); Check 'behind the scroll bar it fades too' "$(Px $m 4 3) / $(Px $m 4 2)" '29,37,45 128 / 10,20,30 254'
$black = New-Object byte[] (280 * 1000 * 4); $white = New-Object byte[] (280 * 1000 * 4); $under = New-Object byte[] (280 * 1000 * 4); (New-Object Random 3).NextBytes($under)
$ms = Fastest { $null = $ST::Mix($black, $white, $under, (New-Object Drawing.Size 280, 1000), 50, (New-Object Drawing.Rectangle 0, 0, 0, 0), [Drawing.Color]::Black) }; Check "fast enough ($ms ms)" ($ms -lt 100) $true

'== See-through: when the panel is solid'
$script:over = $false; $f = NewFolder; $gadget = NewFolder; [void](New-Item -ItemType Directory "$gadget\look"); [IO.File]::WriteAllText("$gadget\look\see-7.png", 'left over')
function FadePanel { $x = NewPanel; $x.GadgetFolder = $gadget; $x.MouseOver = { $script:over }; $x }
function Later($P, [double]$Seconds) { $P.ClockShift = $P.ClockShift + [TimeSpan]::FromSeconds($Seconds) }
$p = FadePanel; [void]$p.Start($f)
Check 'a picture left from a crash is gone at the start' (Test-Path "$gadget\look\see-7.png") $false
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
function See([bool]$Showing) { ($p.SeeThrough($Showing, 0, 0, 0, 0) | ConvertFrom-Json).picture }
Give 90; $a = See $false; Check 'a picture is made' "$($a -like 'look/see-*.png') $(Test-Path "$gadget\$a")" 'True True'
Check 'marked temporary' ([bool]([IO.File]::GetAttributes("$gadget\$a") -band [IO.FileAttributes]::Temporary)) $true
$b = New-Object Drawing.Bitmap (New-Object IO.MemoryStream (, [IO.File]::ReadAllBytes("$gadget\$a"))); Check 'of the whole panel' "$($b.Width)x$($b.Height) $($b.GetPixel(140, 500).R) $($b.GetPixel(140, 500).A) $($b.GetPixel(140, 0).A -lt 140)" '280x1000 90 254 True'
# What the sidebar does with the picture (read from sidebar.exe): a pixel that's fully solid, 255, goes only to the page's window,
# and the background's window gets nothing there. Any other goes only to the background's window, and the page's gets magenta.
Add-Type -ReferencedAssemblies System.Drawing @'
using System; using System.Drawing;
public static class TwoWindows {
    // What's on screen at a point, over a desktop of one gray. Front: how solid the page's window is made, or 0 for the sidebar's own way, by color.
    public static int Red(Bitmap b, int x, int y, int desktop, int front) {
        Color c = b.GetPixel(x, y); bool solid = c.A == 255;
        double back = solid ? desktop : c.R * c.A / 255.0 + desktop * (255 - c.A) / 255.0;
        if (front == 0) return (int)Math.Round(solid ? c.R : back);
        return (int)Math.Round((solid ? c.R : 255) * front / 255.0 + back * (255 - front) / 255.0);
    }
}
'@
$near = { param($x, $want) [Math]::Abs($x - $want) -le 2 }
Check 'the sidebar shows what is drawn' (& $near ([TwoWindows]::Red($b, 140, 500, 200, 0)) 90) $true
Check 'and still does with the box unticked, when the page''s window can''t be seen' (& $near ([TwoWindows]::Red($b, 140, 500, 200, 1)) 90) $true
$most = 0; $all = $ST::Bytes($b); for ($i = 3; $i -lt $all.Length; $i += 4) { if ($all[$i] -gt $most) { $most = $all[$i] } }; Check 'so nothing in it is fully solid' $most 254
Check 'the same again needs no new one' (See $true) ''
Check 'unless the panel was solid in between' "$((See $false) -like 'look/see-*.png')" 'True'
$shades = [byte[]](1..5 | ForEach-Object { 100 + $_ }); $flats = foreach ($n in $shades) { , (Flat 280 1000 ($n, $n, $n, 255)) }; $script:n = 0; $ms = Fastest { $k = $flats[$script:n++]; $p.Shots.Set($k, $false, $size); $p.Shots.Set($k, $true, $size); $p.SeeThrough($true, 0, 0, 0, 0) }; Check "a whole new picture ($ms ms)" ($ms -lt 100) $true
Give 91; $c = See $true; Check 'a change does, with a new name' "$($c -like 'look/see-*.png') $($c -ne $a)" 'True True'
[void]$p.TryLook('{"style":{"clear":60}}'); Check 'and so does the slider' ((See $true) -like 'look/see-*.png') $true
[void]$p.TryLook('{"style":{"clear":60,"background":"#334455"}}'); Check 'and a color' ((See $true) -like 'look/see-*.png') $true
Later $p 0.5; [void]$p.Fade($false); Check 'the sidebar has time to load it' (@(Get-ChildItem "$gadget\look\see-*").Count -gt 0) $true
Later $p 0.7; [void]$p.Fade($false); Check 'then it is deleted' (@(Get-ChildItem "$gadget\look\see-*").Count) 0
Give 92; [void](See $true); $p.Stop(); Check 'also when the panel closes' (@(Get-ChildItem "$gadget\look\see-*").Count) 0
# Closed within a second of the last picture, the sidebar may still have it open.
$p = FadePanel; $p.GadgetFolder = $gadget; [void]$p.Start((NewFolder)); [void]$p.TryLook('{"style":{"clear":50}}'); Give 93; [void](See $false)
$held = [IO.File]::Open((Get-ChildItem "$gadget\look\see-*").FullName, 'Open', 'Read', 'Read'); $p.Stop(); Check 'one the sidebar still has open' (@(Get-ChildItem "$gadget\look\see-*").Count) 1
$held.Dispose(); Pump { -not (Test-Path "$gadget\look\see-*") }; Check 'goes once it lets go' (@(Get-ChildItem "$gadget\look\see-*").Count) 0
Check 'before it starts' "$($p.Fade($false)) $(IsError $p.SeeThrough($false, 0, 0, 0, 0))" '0 0 True'
$p = FadePanel; $p.GadgetFolder = "$gadget\nowhere|"; [void]$p.Start((NewFolder)); [void]$p.TryLook('{"style":{"clear":50}}'); Give 90; Check 'nowhere to put it' (IsError $p.SeeThrough($false, 0, 0, 0, 0)) $true; $p.Stop()

'== See-through: the mouse, with two windows as in the sidebar'
# The sidebar gives a gadget a window for its background, and one in front of it for the page. In the page's window everything
# that isn't on something solid is magenta, which is see-through, so the mouse goes to the background's window there.
# These are far off the screen and never take the keyboard.
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing @'
using System; using System.Drawing; using System.Runtime.InteropServices; using System.Windows.Forms;
public class FarWindow : Form {
    public FarWindow(int x, int y, int w, int h) { FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; StartPosition = FormStartPosition.Manual; Bounds = new Rectangle(x, y, w, h); }
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams { get { CreateParams c = base.CreateParams; c.ExStyle |= 0x08000080; return c; } }
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr w, uint which);
    [DllImport("user32.dll")] static extern bool GetLayeredWindowAttributes(IntPtr w, out uint key, out byte alpha, out uint flags);
    [DllImport("user32.dll")] static extern bool SetLayeredWindowAttributes(IntPtr w, uint key, byte alpha, uint flags);
    public static IntPtr Under(int x, int y) { return GetAncestor(WindowFromPoint(new Point(x, y)), 2); }
    public string Layer() { uint k, f; byte a; GetLayeredWindowAttributes(Handle, out k, out a, out f); return k.ToString("X6") + " " + a + " " + f; }
    public void SetLayer(byte alpha) { SetLayeredWindowAttributes(Handle, 0xFF00FF, alpha, 3); }
}
'@
$frame = New-Object FarWindow -20009, -20005, 329, 954; $sheet = New-Object FarWindow -20000, -20000, 299, 944
$sheet.BackColor = [Drawing.Color]::Magenta; $sheet.TransparencyKey = [Drawing.Color]::Magenta; $firm = New-Object Windows.Forms.Label; $firm.BackColor = [Drawing.Color]::Black; $firm.SetBounds(10, 10, 200, 30); $sheet.Controls.Add($firm)
function Settle { $t = [Diagnostics.Stopwatch]::StartNew(); while ($t.ElapsedMilliseconds -lt 250) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 } }
try {
    $frame.Show(); $sheet.Show($frame); $sheet.SetLayer(255); Settle
    $names = @{ $frame.Handle = 'background'; $sheet.Handle = 'page' }
    function Who($X, $Y) { "$($names[[FarWindow]::Under($X, $Y)])" }
    Check 'the stand-in works like the sidebar' "$(Who -19950 -19975) $(Who -19950 -19500)" 'page background'
    $p = NewPanel; $p.GadgetFolder = $gadget; [void]$p.Start((NewFolder)); $p.GetType().GetField('window', 'NonPublic,Instance').SetValue($p, $sheet.Handle); [void]$p.TryLook('{"style":{"clear":50}}')
    function Mouse-At($X, $Y) { $script:at = At $X $Y; Later $p 1; $p.Fade($false) }
    Check 'over something solid' (Mouse-At -19950 -19975) '0 1'
    Check 'over a see-through part' (Mouse-At -19950 -19500) '0 1'
    Check 'beside the panel, on the sidebar''s own buttons' (Mouse-At -19695 -19500) '50 0'
    Check 'somewhere else' (Mouse-At -15000 -19500) '50 0'
    $cover = New-Object FarWindow -19980, -19600, 200, 200; $cover.Show($frame); Settle
    Check 'over another window that covers it, such as the settings' (Mouse-At -19950 -19500) '50 0'; $cover.Dispose(); Settle
    $p.CatchMouse($true); Check 'with the box ticked, the page''s window is left alone' $sheet.Layer() 'FF00FF 255 3'
    [void]$p.TryLook('{"style":{"clear":50,"solidOnHover":false}}'); $p.CatchMouse($true); Settle
    Check 'unticked, the page gets the mouse everywhere' "$(Who -19950 -19975) $(Who -19950 -19500)" 'page page'
    Check 'and can''t be seen' $sheet.Layer() 'FF00FF 1 2'
    $p.CatchMouse($true); $p.CatchMouse($false); Settle; Check 'solid again, it''s as it was' "$($sheet.Layer()) $(Who -19950 -19500)" 'FF00FF 255 3 background'
    $p.CatchMouse($true); $sheet.SetLayer(153); $p.CatchMouse($true); Check 'the sidebar''s own Opacity changed meanwhile' $sheet.Layer() 'FF00FF 1 2'
    $p.CatchMouse($false); Check 'isn''t lost' $sheet.Layer() 'FF00FF 153 3'
    $sheet.SetLayer(255); $p.CatchMouse($true); $p.Stop(); Check 'closing the panel puts it back too' $sheet.Layer() 'FF00FF 255 3'
    $p.CatchMouse($true); Check 'nothing after that' $sheet.Layer() 'FF00FF 255 3'
}
finally { $sheet.Dispose(); $frame.Dispose() }
