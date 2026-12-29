'== Where the panel goes'
$PL = [ClipboardPanel.Placement]
function Area($X, $Y, $W, $H) { New-Object Drawing.Rectangle $X, $Y, $W, $H }
function Kept($Wanted, $Screens) { $r = $PL::Keep($Wanted, [Drawing.Rectangle[]]$Screens); "$($r.X),$($r.Y) $($r.Width)x$($r.Height)" }
$main = Area 0 0 5120 1392; $left = Area -1920 200 1920 1040
Check 'one on a screen stays where it is' (Kept (Area 3857 0 280 1000) $main) '3857,0 280x1000'
Check 'partly off the right and bottom' (Kept (Area 5000 700 280 1000) $main) '4840,392 280x1000'
Check 'partly off the left and top' (Kept (Area -100 -50 280 1000) $main) '0,0 280x1000'
Check 'on the second screen' (Kept (Area -1000 220 280 1000) ($main, $left)) '-1000,220 280x1000'
Check 'across two, it goes to the one with most of it' (Kept (Area -200 220 280 1000) ($main, $left)) '-280,220 280x1000'
Check 'a screen that is gone: the nearest one' (Kept (Area -1000 220 280 1000) $main) '0,220 280x1000'
Check 'far away from every screen' (Kept (Area 90000 90000 280 1000) ($main, $left)) '4840,392 280x1000'
Check 'taller than the screen: it is fitted' (Kept (Area -1000 220 280 1300) ($main, $left)) '-1000,200 280x1040'
Check 'no screen at all, as when one is being changed' (Kept (Area 5 6 280 1000) @()) '5,6 280x1000'
Check 'it starts at the right edge of the main screen' "$($PL::Start((New-Object Drawing.Size 280, 1000), [Drawing.Rectangle[]]($main, $left)))" '{X=4832,Y=8}'

'== Remembering it'
$f = NewFolder; $s = [ClipboardPanel.Spot]::Load($f)
function Spot-Of($S) { "[$($S.At)] $($S.Locked) $($S.OnTop)" }
Check 'at the very start' (Spot-Of $s) '[] False False'
$s.At = At -1000 220; $s.Locked = $true; $s.OnTop = $true; Check 'saved' $s.Save($f) $true
Check 'and read back' (Spot-Of ([ClipboardPanel.Spot]::Load($f))) '[{X=-1000,Y=220}] True True'
$s.Locked = $false; [void]$s.Save($f); Check 'saved again over the first one' "$(Spot-Of ([ClipboardPanel.Spot]::Load($f))) $(@(Get-ChildItem $f).Name)" '[{X=-1000,Y=220}] False True window.json'
foreach ($bad in 'damaged', '[]', '{"x":"5","y":{},"locked":"yes","onTop":1}', '{"x":5}', '') { [IO.File]::WriteAllText("$f\window.json", $bad); Check "damaged: $bad" (Spot-Of ([ClipboardPanel.Spot]::Load($f))) '[] False False' }
Check 'nowhere to save' $s.Save("$f\window.json") $false
