'== Moving the panel'
function MovePanel {
    $x = NewPanel; $script:place = At 1000 100; $script:moves = @(); $script:sizes = @()
    $x.PlaceNow = { $script:place }; $x.MoveTo = { param($to, $done) $script:place = $to; $script:moves += "$($to.X),$($to.Y) $done" }; $x.SizeTo = { param($s, $done) $script:sizes += "$($s.Width)x$($s.Height) $done" }
    $x
}
function Wait-Move { $t = [Diagnostics.Stopwatch]::StartNew(); while ($t.ElapsedMilliseconds -lt 120) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 5 } }
$f = NewFolder; $p = MovePanel; $p.DataFolder = $f
Check 'the page opens it with the program''s own folder' "$($p.Begin()) $(Test-Path "$f\panel.lock")" '{} True'
$script:at = At 500 500; $script:down = $true; Check 'a press on an empty part' $p.StartMove() '{}'
$script:at = At 503 502; Wait-Move; Check 'a hand that only shakes moves nothing' ($script:moves -join ' ') ''
$script:at = At 520 490; Wait-Move; Check 'a drag moves it as far as the mouse' $script:moves[-1] '1020,90 False'
$script:at = At 480 700; Wait-Move; Check 'and on' $script:moves[-1] '980,300 False'
$script:down = $false; $script:at = At 470 700; Wait-Move; Check 'until it is let go' $script:moves[-1] '970,300 True'
$n = $script:moves.Count; $script:at = At 10 10; Wait-Move; Check 'and no further' $script:moves.Count $n
$script:down = $true; [void]$p.StartMove(); Wait-Move; $script:down = $false; Wait-Move; Check 'a click moves nothing' $script:moves.Count $n

'== Locked'
Check 'unlocked at first' $p.Locked() $false
$script:down = $true; $script:at = At 100 100; [void]$p.StartMove(); $script:at = At 150 100; Wait-Move; $n = $script:moves.Count; Check 'being moved' ($script:moves[-1] -like '*False') $true
$p.Lock($true); $script:at = At 250 100; Wait-Move; Check 'locking stops that' "$($script:moves.Count) $($p.Locked())" "$n True"
[void]$p.StartMove(); $script:at = At 400 400; Wait-Move; Check 'a drag moves nothing' $script:moves.Count $n
foreach ($edge in 'right', 'bottom', 'corner') { $script:at = At 100 100; $script:down = $true; $said = $p.StartResize($edge); $script:at = At 160 160; $r = $p.PanelSize() | ConvertFrom-Json; $script:down = $false; Check "the $edge changes no size" "$said $($r.width)x$($r.height) $($r.done)" '{} 280x1000 True' }
$p.Lock($false); $script:at = At 100 100; $script:down = $true; [void]$p.StartResize('corner'); $script:at = At 160 40; [void]$p.PanelSize(); Check 'unlocked, it does again' $script:sizes[-1] '340x940 False'; $script:down = $false; [void]$p.PanelSize(); Check 'to the end' $script:sizes[-1] '340x940 True'
$p.Lock($true); $script:down = $true; [void]$p.StartResize('corner'); $script:down = $false; [void]$p.PanelSize(); $script:down = $true; [void]$p.StartResize('corner'); $script:down = $false; Check 'two presses on the corner do nothing while it''s locked' "$(($p.PanelSize() | ConvertFrom-Json).width)" 340
SendText $p 'still recording'; Check 'clips still come in' (Titles2 $p) 'still recording'
$id = (View $p).rows[0].id; $script:down = $false; [void]$p.Press($id, 'row'); Pump { $script:written }; Check 'and can be copied' $script:written.GetData('UnicodeText', $false) 'still recording'
$script:down = $true; $script:at = At 10 10; [void]$p.Press($id, 'row'); $script:at = At 60 60; $script:dragged = $null; Pump { $script:dragged }; $script:down = $false; Check 'and dragged out' $script:dragged.GetData('UnicodeText', $false) 'still recording'

'== Growing stops at the end of the screen'
$p.Lock($false); $p.ClockShift = [TimeSpan]::FromMinutes(1); $script:place = At 4700 600; $script:down = $true; $script:at = At 0 0; [void]$p.StartResize('corner'); $script:at = At 900 900; [void]$p.PanelSize(); Check 'at the right and the bottom' $script:sizes[-1] '420x792 False'
$script:down = $false; [void]$p.PanelSize()

'== The panel''s own menu'
$script:opened = 0; $p.OwnMenu = { $script:opened++; $script:during = $p.IsPaused }
Check 'a right-click on an empty part' "$($p.PanelMenu())" '{}'; Pump { $script:opened }; Check 'opens it once' $script:opened 1
$p.OpenSoon({ $script:opened += 10 }); Pump { $script:opened -gt 1 }; Check 'so does the icon by the clock' $script:opened 11
$menu = [ClipboardPanel.PopupMenu]::MakeTicked([string[]]('One', '-', 'Two & more'), [bool[]]($false, $false, $true))
Check 'its choices, line and check mark' "$(ReadMenu $menu) $([T3.M]::GetMenuState($menu, 0, 0x400) -band 8) $([T3.M]::GetMenuState($menu, 2, 0x400) -band 8)" '1 One,line,3 Two && more 0 8'; [void][T3.M]::DestroyMenu($menu)
$p.Stop(); Check 'after it stops, nothing' (IsError $p.StartMove()) $true; Check 'and no menu' (IsError $p.PanelMenu()) $true

'== Keys and drops'
$PB = [ClipboardPanel.PageBrowser]; function Typing($Key, $Held = 'None') { $PB::IsForTyping([Windows.Forms.Keys]$Key, [Windows.Forms.Keys]$Held) }
Check 'keys for typing' (@((Typing 'A'), (Typing 'Enter'), (Typing 'Down'), (Typing 'V' 'Control'), (Typing 'Left' 'Control'), (Typing 'Q' 'Control, Alt'), (Typing 'F4' 'Alt')) -join ' ') 'True True True True True True True'
Check 'the browser''s own are off' (@((Typing 'F5'), (Typing 'F1'), (Typing 'P' 'Control'), (Typing 'N' 'Control'), (Typing 'F' 'Control'), (Typing 'R' 'Control'), (Typing 'O' 'Control'), (Typing 'Left' 'Alt')) -join ' ') 'False False False False False False False False'
$script:got = ''; $in = New-Object ClipboardPanel.DropIn ([Action[string, string[]]] { param($t, $n) $script:got = "[$t] $($n -join '|')" })
$in.Take((Data @{ UnicodeText = 'some words' })); Check 'words dropped' $script:got '[some words] '
$in.Take((Data @{ FileDrop = [string[]]('C:\made up\1.pdf', 'C:\made up\2.pdf') })); Check 'files dropped, with where they are' $script:got '[] C:\made up\1.pdf|C:\made up\2.pdf'
$in.Take((Data @{ Bitmap = (Colored 5 5) })); Check 'something else' $script:got '[] '

'== Show desktop'
$DT = [ClipboardPanel.Desktop]; $above = [Func[IntPtr, IntPtr]] { param($w) [IntPtr]([Math]::Max(0, [int]$w - 1)) }   # 1 is in front, then 2, 3...
Check 'the desktop''s windows' "$($DT::Is('Progman')) $($DT::Is('WorkerW')) $($DT::Is('Notepad'))" 'True True False'
Check 'the desktop in front of the panel' $DT::Covers([IntPtr]3, [IntPtr]7, $above) $true
Check 'the panel in front of the desktop, as usual' $DT::Covers([IntPtr]7, [IntPtr]3, $above) $false
Check 'windows that never end' $DT::Covers([IntPtr]7, [IntPtr]3, [Func[IntPtr, IntPtr]] { param($w) $w }) $false

'== The see-through picture'
$k = [ClipboardPanel.PictureWindow]::Weakened([byte[]](200, 100, 50, 128, 9, 9, 9, 0, 1, 2, 3, 255)); Check 'colors as Windows wants them' ($k -join ' ') '100 50 25 128 0 0 0 0 1 2 3 255'
