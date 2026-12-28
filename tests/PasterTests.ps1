'== Pasting into the program in use'
$t0 = [DateTime]::UtcNow; $here = [IntPtr]77; $other = [IntPtr]88
$script:front = [IntPtr]1; $script:log = @(); $script:enter = $false; $script:admin = $false; $script:back = $true
function Stand($Paster) {
    $Paster.BringBack = { param($w) $script:log += "back $w"; $script:back }; $Paster.RunsAsAdministrator = { $script:admin }
    $Paster.InFront = { $script:front }; $Paster.EnterDown = { $script:enter }; $Paster.PressCtrlV = { $script:log += 'paste' }
}
function Fresh { $script:log = @(); $script:front = [IntPtr]1; $script:enter = $false; $script:admin = $false; $script:back = $true; $x = New-Object ClipboardPanel.Paster; Stand $x; $x }
function LookAt($X, [int]$Ms) { "$($X.Look($t0.AddMilliseconds($Ms)))" }
$x = Fresh; $x.Begin($here, $t0)
Check 'waits until the program is in front' "$(LookAt $x 0) $($script:log -join ',')" 'Waiting back 77'
$script:front = $here; Check 'then pastes once' "$(LookAt $x 30) $(LookAt $x 45) $($script:log -join ',')" 'Pasted Waiting back 77,paste'
$x = Fresh; $x.Begin($here, $t0); [void](LookAt $x 0); $script:front = $other
Check 'another program came forward instead' "$(LookAt $x 400) $(LookAt $x 510) $($script:log -join ',')" 'Waiting CantPaste back 77'
$script:front = $here; Check 'and it does not paste later' "$(LookAt $x 600) $($script:log -join ',')" 'Waiting back 77'
$x = Fresh; $script:back = $false; $x.Begin($here, $t0); Check 'the program is gone' "$(LookAt $x 0) $($script:log -contains 'paste')" 'CantPaste False'
$x = Fresh; $x.Begin([IntPtr]::Zero, $t0); Check 'there was no program' "$(LookAt $x 0) $($script:log.Count)" 'CantPaste 0'
$x = Fresh; $script:admin = $true; $script:front = $here; $x.Begin($here, $t0); Check 'a program running as administrator' "$(LookAt $x 0) $(LookAt $x 30) $($script:log -join ',')" 'CantPaste Waiting back 77'
$x = Fresh; $script:enter = $true; $x.Begin($here, $t0); $script:front = $here
Check 'Enter is let go first, so it is not typed there' "$(LookAt $x 100) $($script:log.Count)" 'Waiting 0'
$script:enter = $false; Check 'then it goes on' "$(LookAt $x 120) $($script:log -join ',')" 'Pasted back 77,paste'
$x = Fresh; $script:enter = $true; $x.Begin($here, $t0); $script:front = $here; Check 'a stuck Enter does not hold it up for good' "$(LookAt $x 990) $(LookAt $x 1010)" 'Waiting Pasted'

'== The keys it presses'
function Keys([int[]]$Held) { $h = $Held; [ClipboardPanel.Paster]::Keys([Func[int, bool]] { param($k) $h -contains $k }) -join ' ' }
Check 'Ctrl+V' (Keys @()) '17 86 -86 -17'
Check 'Shift is let go first' (Keys @(0xA0)) '-160 17 86 -86 -17'
Check 'Ctrl, Alt and the Windows key too' (Keys @(0xA2, 0xA4, 0x5B)) '17 -164 -91 86 -86 -17 -162'
Check 'this session is not above itself' ([ClipboardPanel.Paster]::IsAbove([Diagnostics.Process]::GetCurrentProcess().Id)) $false
Check 'a system program is' ([ClipboardPanel.Paster]::IsAbove(4)) $true

'== Paste from the panel'
$p = NewPanel; Stand $p.Paster; $script:log = @(); $script:enter = $false; $script:admin = $false; $script:back = $true; [void]$p.Start((NewFolder))
Send $p (Data @{ UnicodeText = 'styled'; 'Rich Text Format' = (Raw (Ascii '{\rtf1 one}')) }); $id = (View $p).rows[0].id; SendText $p 'other'
$script:toFront.Invoke($here); $script:front = $here; $script:written = $null
Check 'paste' $p.Paste($id, $false) '{}'; Pump { $script:log -contains 'paste' }
Check 'copied, then pasted in the right program' "$($script:written.GetData('UnicodeText', $false)) $($script:written.GetDataPresent('Rich Text Format', $false)) $($script:log -join ',') $(Titles2 $p)" 'styled True back 77,paste styled,other'
$script:log = @(); [void]$p.Paste($id, $true); Pump { $script:log -contains 'paste' }; Check 'as plain text' "$($script:written.GetDataPresent('Rich Text Format', $false)) $($script:log -join ',')" 'False back 77,paste'
$script:log = @(); $script:enter = $true; [void]$p.Paste($id, $false); [void]$p.Paste($id, $false); Pump { $false } 1; $script:enter = $false; Pump { $script:log -contains 'paste' }; Pump { $false } 1
Check 'holding Enter pastes once' ($script:log -join ',') 'back 77,paste'
$script:log = @(); $script:admin = $true; [void]$p.Paste($id, $false); Pump { (View $p).notice }; Check 'administrator: says what to do' "$((View $p).notice) $($script:log -join ',')" 'Press Ctrl+V to paste back 77'
$script:log = @(); $script:incoming = 'busy'; Check 'clipboard locked: nothing is pressed' "$(IsError $p.Paste($id, $false)) $($script:log.Count)" 'True 0'; Pump { $false } 1; Check 'not later either' $script:log.Count 0
$script:log = @(); Check 'leaving goes back without pasting' "$($p.Leave()) $($script:log -join ',')" '{} back 77'
$p.Stop()
