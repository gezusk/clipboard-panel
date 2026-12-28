Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class Sender { [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr w, uint m, IntPtr a, IntPtr b); }'
function PressKeys($P) { [void][Sender]::SendMessage($P.Hotkey.Handle, 0x312, [IntPtr]1, [IntPtr]::Zero) }
'== The shortcut'
$script:asked = $null; $script:letGo = 0
$p = NewPanel; $p.Hotkey.Register = { param($w, $id, $mods, $key) $script:asked = "$($mods.ToString('x')) $($key.ToString('x'))"; $true }; $p.Hotkey.Unregister = { param($w) $script:letGo++ }
[void]$p.Start((NewFolder))
Check 'Ctrl + `, and holding it down counts once' $script:asked '4002 c0'
Check 'nothing pressed yet' $p.Shortcut() 0
$script:fronted = @(); $p.BringToFront = { param($w) $script:fronted += "$w"; $true }; $p.Attach($null)
PressKeys $p; Check 'pressed' "$($p.Shortcut()) $($script:fronted.Count)" '1 1'
PressKeys $p; Check 'and again' $p.Shortcut() 2
Check 'no notice' (View $p).notice ''
SendText $p 'one'; $p.PickFromMenu = { $script:menus++; PressKeys $p; -1 }; $script:menus = 0; [void]$p.Menu((View $p).rows[0].id); Pump { $script:menus }
Check 'nothing while a menu is open' "$($script:menus) $($p.Shortcut())" '1 2'
$p.Stop(); Check 'let go when the gadget stops' $script:letGo 1
$p = NewPanel; $p.Hotkey.Register = { $false }; Check 'when it is taken, the panel still starts' $p.Start((NewFolder)) '{}'
Check 'and says so' (View $p).notice 'The shortcut Ctrl + ` is used by another program'
SendText $p 'works'; Check 'and everything else works' (Titles2 $p) 'works'; $p.Stop()

'== Names of shortcuts'
$H = [ClipboardPanel.Hotkey]
$codes = @{ 75 = 'K'; 53 = '5'; 112 = 'F1'; 123 = 'F12'; 192 = '`'; 220 = '\'; 222 = "'"; 187 = '='; 188 = ',' }
Check 'each kind of key' (@($codes.Keys | Where-Object { $n = $H::Name($_, $true, $false, $true); $n -ne "Ctrl + Shift + $($codes[$_])" -or -not $H::IsAllowed($n) }).Count) 0
Check 'all three together' $H::Name(75, $true, $true, $true) 'Ctrl + Alt + Shift + K'
Check 'keys without a name' "$($H::Name(13, $true, $false, $false))$($H::Name(91, $true, $false, $false))$($H::Name(17, $true, $false, $false))" ''
foreach ($k in 'K', 'Shift + K', 'F5', '', 'Win + K', 'Ctrl', 'Ctrl + ', 'Shift + Ctrl + K', 'ctrl + k', 'Ctrl + Enter') { Check "refused: '$k'" $H::WhyNot($k) 'Use Ctrl or Alt with another key' }
foreach ($k in 'Ctrl + C', 'Ctrl + V', 'Alt + F4') { Check "refused: $k" $H::WhyNot($k) "$k is needed in other programs" }
Check 'but with Shift it can be used' $H::WhyNot('Ctrl + Shift + C') ''

'== Changing the shortcut'
# Stands in for Windows: knows what the panel holds and what other programs hold.
$script:holds = @{}; $script:others = @('2 4b')   # another program has Ctrl + K
function Windows($P) {
    $P.Hotkey.Register = { param($w, $id, $mods, $key) $k = "$(($mods -band 0xf).ToString('x')) $($key.ToString('x'))"; if ($script:others -contains $k -or $script:holds.Values -contains $k) { $false } else { $script:holds["$id"] = $k; $true } }
    $P.Hotkey.Unregister = { param($w, $id) $script:holds.Remove("$id") }
}
function Holds { ($script:holds.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ',' }
$f = NewFolder; $p = NewPanel; Windows $p; [void]$p.Start($f)
Check 'holds the usual one' (Holds) '1=2 c0'
$r = $p.CheckShortcut(74, $true, $false, $true) | ConvertFrom-Json; Check 'a free one' "$($r.keys)|$($r.message)" 'Ctrl + Shift + J|'
$r = $p.CheckShortcut(75, $true, $false, $false) | ConvertFrom-Json; Check 'one another program has' "$($r.keys)|$($r.message)" 'Ctrl + K|Ctrl + K is used by another program'
$r = $p.CheckShortcut(75, $false, $false, $true) | ConvertFrom-Json; Check 'without Ctrl or Alt' "$($r.keys)|$($r.message)" 'Shift + K|Use Ctrl or Alt with another key'
$r = $p.CheckShortcut(13, $true, $false, $false) | ConvertFrom-Json; Check 'a key that has no name' "$($r.keys)|$($r.message)" "|That key can't be used"
$r = $p.CheckShortcut(192, $true, $false, $false) | ConvertFrom-Json; Check 'the one in use is fine' "$($r.keys)|$($r.message)" 'Ctrl + `|'
Check 'trying one keeps nothing' (Holds) '1=2 c0'
[void]$p.HoldShortcut($true); Check 'let go while the box has the cursor' (Holds) ''
$r = $p.CheckShortcut(192, $true, $false, $false) | ConvertFrom-Json; Check 'the current one typed into the box' "$($r.keys)|$($r.message)" 'Ctrl + `|'
[void]$p.HoldShortcut($false); Check 'and back when it leaves' (Holds) '1=2 c0'
[void]$p.HoldShortcut($true); [void]$p.CancelSettings(); Check 'back on Cancel' (Holds) '1=2 c0'
[void]$p.HoldShortcut($true); [void]$p.SaveSettings('{"mostClips":400}'); Check 'back on OK' (Holds) '1=2 c0'
[void]$p.HoldShortcut($true); [void]$p.SaveSettings('{"shortcut":"Ctrl + Shift + J"}'); Check 'a new one' "$(Holds) $(($p.ReadSettings() | ConvertFrom-Json).shortcut)" '1=6 4a Ctrl + Shift + J'
PressKeys $p; Check 'works' $p.Shortcut() 1
[void]$p.SaveSettings('{"shortcut":"Ctrl + K","mostClips":300}'); $r = $p.ReadSettings() | ConvertFrom-Json
Check 'taken in the meantime: the old one stays, the rest is saved' "$(Holds) $($r.shortcut) $($r.mostClips)" '1=6 4a Ctrl + Shift + J 300'
Check 'and the panel says so' (View $p).notice 'Ctrl + K is used by another program. The shortcut is still Ctrl + Shift + J.'
[void]$p.SaveSettings('{"shortcutOn":false}'); Check 'off' (Holds) ''
[void]$p.HoldShortcut($true); [void]$p.HoldShortcut($false); Check 'stays off' (Holds) ''
$p.Stop(); $p = NewPanel; Windows $p; [void]$p.Start($f); Check 'still off after a restart' "$(Holds) $((View $p).notice)" ' '
[void]$p.SaveSettings('{"shortcutOn":true}'); Check 'on again, as it was' (Holds) '1=6 4a'
$p.Stop(); Check 'nothing held after closing' (Holds) ''
$script:others += '6 4a'; $p = NewPanel; Windows $p; [void]$p.Start($f)
Check 'taken at the start: the panel says so' (View $p).notice 'The shortcut Ctrl + Shift + J is used by another program'
Check 'and so does the window' ($p.ReadSettings() | ConvertFrom-Json).message 'Ctrl + Shift + J is used by another program'
$p.Stop()
