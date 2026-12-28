'== Is a press a click or a drag'
function Pressed([object[]]$Looks) { $pr = New-Object ClipboardPanel.Press (At 100 100); (@(foreach ($l in $Looks) { "$($pr.Look($l[0], (At $l[1] $l[2])))" }) -join ',') }
Check 'let go where it was pressed' (Pressed @(($true, 100, 100), ($false, 100, 100))) 'Waiting,Click'
Check 'moved 4 pixels and let go' (Pressed @(($true, 104, 96), ($false, 104, 96))) 'Waiting,Click'
Check 'moved 5 pixels' (Pressed @(, ($true, 105, 100))) 'Drag'
Check 'moved 5 pixels up' (Pressed @(, ($true, 100, 95))) 'Drag'
Check 'letting go after a drag is not a click' (Pressed @(($true, 100, 110), ($false, 100, 110), ($false, 100, 100))) 'Drag,Waiting,Waiting'
Check 'already let go at the first look' (Pressed @(, ($false, 100, 100))) 'Click'
Check 'a click counts once' (Pressed @(($false, 100, 100), ($false, 100, 100))) 'Click,Waiting'

'== Presses on clips'
$p = NewPanel; [void]$p.Start((NewFolder)); SendText $p 'one'; SendText $p 'two'
$id = (View $p).rows[1].id
$script:down = $true; $script:at = At 100 100
Check 'press' $p.Press($id, 'row') '{}'
Pump { $script:written } 1; Check 'nothing happens while the button is down' ($null -eq $script:written) $true
$t = [Diagnostics.Stopwatch]::StartNew(); $script:down = $false; Pump { $script:written }
Check 'letting go copies' "$($script:written.GetData('UnicodeText', $false)) $(Titles2 $p)" 'one one,two'
$v = View $p; Check 'the copied clip flashes' "$($v.rows[0].copied) $($v.rows[1].copied)" 'True False'
$before = $p.Version(); Pump { $p.Version() -ne $before } 3
Check "and stops after 0.6 seconds (took $($t.ElapsedMilliseconds) ms)" "$((View $p).rows[0].copied) $($t.ElapsedMilliseconds -ge 580 -and $t.ElapsedMilliseconds -lt 1200)" 'False True'
$script:written = $null; Pump { $false } 1; Check 'one press copies once' ($null -eq $script:written) $true

$script:down = $true; [void]$p.Press($id, 'row'); $script:at = At 100 110; Pump { $script:dragged }
Check 'moving with the button down drags' $script:dragged.GetData('UnicodeText', $false) 'one'
$script:down = $false; Pump { $script:written } 1; Check 'and a drag never copies' ($null -eq $script:written) $true
Clear-Noted; $script:dragged = $null; $script:down = $true; [void]$p.Press($id, 'icon'); $script:at = At 100 130; Pump { $script:dragged }; $script:down = $false; Pump { Noted } 1
Check 'dragging by the icon never opens' "$($null -ne $script:dragged) $(Noted)" 'True '
[void]$p.Press($id, 'icon'); Pump { Noted }
Check 'clicking the icon opens' ((Noted) -like 'run *\Clip.txt') $true
Check 'and does not copy' ($null -eq $script:written) $true
Check 'press on a clip that is gone' (IsError $p.Press('nope', 'row')) $true
Check 'press on an unknown part' (IsError $p.Press($id, 'nope')) $true
$script:down = $true; [void]$p.Press($id, 'row'); [void]$p.Delete($id); $script:down = $false; Pump { (View $p).notice -like 'That*' }
Check 'the clip goes away during the press' "$($null -eq $script:written) $((View $p).notice)" 'True That clip is no longer here'
$id = (View $p).rows[0].id; $script:down = $true; [void]$p.Press($id, 'row'); $p.Stop(); $script:down = $false; Pump { $script:written } 1
Check 'the gadget closes during the press' ($null -eq $script:written) $true
