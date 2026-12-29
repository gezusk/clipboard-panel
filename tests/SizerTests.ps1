'== The panel''s size'
$screen = New-Object Drawing.Rectangle 0, 0, 5120, 1392
function Sized([string]$Edge, [int]$Dx, [int]$Dy, $Screen = $screen) { $z = (New-Object ClipboardPanel.Sizer (New-Object Drawing.Size 280, 1000), (At 50 60), $Edge).At((At (50 + $Dx) (60 + $Dy)), $Screen); "$($z.Width)x$($z.Height)" }
Check 'the right edge changes only the width' (Sized 'right' 40 50) '320x1000'
Check 'the bottom edge only the height' (Sized 'bottom' 40 50) '280x1050'
Check 'the corner both' (Sized 'corner' 40 -50) '320x950'
Check 'no move, no change' (Sized 'corner' 0 0) '280x1000'
Check 'the smallest' (Sized 'corner' -5000 -5000) '220x300'
Check 'the largest' (Sized 'corner' 5000 5000) '700x1392'
Check 'a small screen' (Sized 'corner' 5000 5000 (New-Object Drawing.Rectangle 0, 0, 640, 480)) '640x480'
Check 'an edge it does not know' (Throws { New-Object ClipboardPanel.Sizer (New-Object Drawing.Size 280, 1000), (At 0 0), 'top' }) 'ArgumentException'

function SizePanel { $x = NewPanel; $x.RoomFor = { $script:room }; $x.PageFolder = $script:gadget; $x }
function Size-Of($P) { $r = $P.PanelSize() | ConvertFrom-Json; "$($r.width)x$($r.height) $($r.done)" }
function Saved { $j = [IO.File]::ReadAllText("$f\settings.json") | ConvertFrom-Json; "$($j.width)x$($j.height)" }
$script:room = $screen; $script:gadget = NewFolder; [void](New-Item -ItemType Directory $gadget); $f = NewFolder
$p = SizePanel; [void]$p.Start($f)
Check 'the starting size, with the picture it came with' "$(Size-Of $p) $(($p.PanelSize() | ConvertFrom-Json).background)" '280x1000 True images/panel.png'
$script:at = At 500 500; $script:down = $true; Check 'pressing the corner' $p.StartResize('corner') '{}'
$script:at = At 540 450; Check 'follows the mouse' (Size-Of $p) '320x950 False'
Check 'nothing saved while it is held' (Test-Path "$f\settings.json") $false
$script:at = At 600 400; Check 'and on' (Size-Of $p) '380x900 False'
$script:down = $false; $script:at = At 900 900; $r = $p.PanelSize() | ConvertFrom-Json; Check 'ends where it was let go' "$($r.width)x$($r.height) $($r.done)" '380x900 True'
Check 'saved' (Saved) '380x900'
$png = "$gadget\$($r.background)"; Check 'a new picture of that size, in the gadget' "$($r.background -like 'look/*.png') $(PngSize ([IO.File]::ReadAllBytes($png)))" 'True 380x900'
$b = New-Object Drawing.Bitmap $png; Check 'square, because Windows rounds the corners, and in the panel''s colors' "$($b.GetPixel(0, 0).Name) $($b.GetPixel(379, 899).Name) $($b.GetPixel(190, 450).Name)" 'ff0d1014 ff0d1014 ff1d252d'; $b.Dispose()
$when = (Get-Item "$f\settings.json").LastWriteTimeUtc; Start-Sleep -Milliseconds 30; [void](Size-Of $p); Check 'saved once' ((Get-Item "$f\settings.json").LastWriteTimeUtc -eq $when) $true
$p.ClockShift = [TimeSpan]::FromMinutes(1)
$script:down = $true; $script:at = At 100 100; [void]$p.StartResize('right'); $script:down = $false; Check 'a press without a move changes nothing' (Size-Of $p) '380x900 True'
$script:down = $true; [void]$p.StartResize('corner'); $script:down = $false; [void](Size-Of $p); $script:down = $true; [void]$p.StartResize('corner'); $script:down = $false
Check 'two presses on the corner: the starting size' "$(Size-Of $p) $(Saved)" '280x1000 True 280x1000'
$p.ClockShift = [TimeSpan]::FromMinutes(2); $script:down = $true; [void]$p.StartResize('corner'); $script:at = At 150 100; [void](Size-Of $p); $script:down = $false; [void](Size-Of $p); $script:down = $true; [void]$p.StartResize('corner'); $script:down = $false
Check 'a drag and then a press is not two presses' (Size-Of $p) '330x1000 True'
$p.ClockShift = [TimeSpan]::FromMinutes(3); $script:down = $true; [void]$p.StartResize('corner'); $script:down = $false; [void](Size-Of $p); $p.ClockShift = [TimeSpan]::FromMinutes(4); $script:down = $true; [void]$p.StartResize('corner'); $script:down = $false
Check 'nor are two slow ones' (Size-Of $p) '330x1000 True'
Check 'an unknown edge' (IsError $p.StartResize('top')) $true
[void]$p.SaveSettings('{"mostClips":50}'); Check 'OK in the settings keeps the size' "$(Size-Of $p) $(Saved)" '330x1000 True 330x1000'
$many = 0; foreach ($i in 1..6) { $p.ClockShift = [TimeSpan]::FromMinutes(5 + $i); $script:down = $true; $script:at = At 100 100; [void]$p.StartResize('bottom'); $script:at = At 100 (100 - $i); [void](Size-Of $p); $script:down = $false; [void](Size-Of $p) }
Check 'old pictures are cleaned up' (@(Get-ChildItem "$gadget\look").Count -le 2) $true
$p.Stop(); $p = SizePanel; [void]$p.Start($f); Check 'after a restart' (Size-Of $p) '330x979 True'
$script:room = New-Object Drawing.Rectangle 0, 0, 1366, 728; Check 'a smaller screen' "$(Size-Of $p) $($p.Room()) $(Saved)" '330x728 True 728 330x979'
$script:room = $screen; Check 'and the large one again' (Size-Of $p) '330x979 True'; $p.Stop()
$script:gadget = "$gadget\nowhere\x"; $p = SizePanel; [IO.File]::WriteAllText("$gadget".Replace('\nowhere\x', '\nowhere'), 'in the way'); [void]$p.Start($f)
Check 'when no picture can be drawn, the one it came with' (($p.PanelSize() | ConvertFrom-Json).background) 'images/panel.png'; $p.Stop()
foreach ($n in 'json', 'bak') { [IO.File]::WriteAllText("$f\settings.$n", 'damaged') }
$script:gadget = ''; $p = SizePanel; [void]$p.Start($f); $script:down = $true; $script:at = At 100 100; [void]$p.StartResize('right'); $script:at = At 200 100; [void](Size-Of $p); $script:down = $false
Check 'resizing works with damaged settings' (Size-Of $p) '380x1000 True'
Check 'but does not make them count' "$([IO.File]::ReadAllText("$f\settings.json")) $(($p.ReadSettings() | ConvertFrom-Json).message -ne '')" 'damaged True'; $p.Stop()
