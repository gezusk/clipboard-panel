'== Names'
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder)
function Pick([string]$Id, [string]$Choose, $Typed = $null) { $script:choose = $Choose; $script:typed = $Typed; $script:asked = ''; $script:offered = $null; [void]$p.Menu($Id); Pump { $script:offered }; $script:offered }
function Pinned { (@((View $p 'pinned').rows | ForEach-Object { if ($_.heading) { "[$($_.heading) $($_.clips)$(if ($_.folded) { ' folded' })]" } else { $_.title } }) -join ',') }
function IdOf([string]$Title, [string]$Tab = 'text') { ((View $p $Tab).rows | Where-Object title -ceq $Title).id }
Send $p (Data @{ UnicodeText = "Restart-Service Spooler`r`n-Force"; 'Rich Text Format' = (Raw (Ascii '{\rtf1{\fonttbl{\f0 Consolas;}}\f0\b x}')) })
$id = (View $p).rows[0].id
Check 'choices' ((Pick $id 'Name...' '  Restart print spooler ') -replace "`n", '>') 'Open,Open With...,Copy,Copy as plain text,Pin,Name...,Move to group>No group,Move to group>New group...,Delete'
Check 'asks for the name' $script:asked 'Name this clip/Name:/'
$r = (View $p 'pinned').rows[0]; Check 'named, and pinned' "$($r.title) / $($r.detail) / $($r.named) / $($r.font)$($r.bold) / $((View $p).total)" 'Restart print spooler / Restart-Service Spooler -Force / True / False / 0'
[void](Pick $id 'Name...' $null); Check 'opens with the name, and Cancel changes nothing' "$($script:asked) $((View $p 'pinned').rows[0].title)" 'Name this clip/Name:/Restart print spooler Restart print spooler'
[void]$p.Search('print spooler'); Check 'found by its name' (Pinned) 'Restart print spooler'; [void]$p.Search('force restart-service'); Check 'and by its contents' (Pinned) 'Restart print spooler'
[void]$p.Search('print force'); Check 'or some of each' (Pinned) 'Restart print spooler'; [void]$p.Search('')
[void](Pick $id 'Name...' ("a`r`nb`t" + ('c' * 200))); $n = (View $p 'pinned').rows[0].title; Check 'one line, 100 characters' "$($n.Length) $($n.StartsWith('a b ccc'))" '100 True'
[void](Pick $id 'Name...' '   '); $r = (View $p 'pinned').rows[0]; Check 'an empty name removes it' "$($r.title) $($r.named)" 'Restart-Service Spooler -Force False'
[void](Pick $id 'Name...' '<b>bold</b>'); [void](Pick $id 'Unpin'); $r = (View $p).rows[0]; Check 'unpinned, it keeps its name' "$($r.title) $($r.named)" '<b>bold</b> True'
$sh = New-Object ClipboardPanel.Clip; $sh.Name = 'short'; Check 'the preview of a named clip shows even short contents' ([ClipboardPanel.Preview]::Contents($sh, (NewPayload 'abc')).Text) 'abc'

'== Groups'
SendText $p 'one'; SendText $p 'two'; SendText $p 'three'; SendText $p 'loose'
[void]$p.Pin((IdOf 'loose'), $true)
[void](Pick (IdOf 'one') "Move to group`nNew group..." 'PowerShell'); Check 'asks for the group' $script:asked 'New group/Group name:/'
Check 'a new group, below clips without one' (Pinned) 'loose,[PowerShell 1],one'
Check 'groups are offered' ((Pick (IdOf 'two') "Move to group`nPowerShell") -replace "`n", '>') 'Open,Open With...,Copy,Copy as plain text,Pin,Name...,Move to group>PowerShell,Move to group>No group,Move to group>New group...,Delete'
Check 'no group is grayed for a clip without one' $script:grayed "Move to group`nNo group"
Check 'pinned and moved' (Pinned) 'loose,[PowerShell 2],two,one'
[void](Pick (IdOf 'three') "Move to group`nNew group..." ' POWERSHELL '); Check 'capitals make no second group' (Pinned) 'loose,[PowerShell 3],three,two,one'
[void](Pick (IdOf 'three' 'pinned') "Move to group`nNew group..." 'Email <b>'); Check 'A to Z' (Pinned) 'loose,[Email <b> 1],three,[PowerShell 2],two,one'
Check 'its own group is grayed' "$(Pick (IdOf 'three' 'pinned') '' | Out-Null)$($script:grayed)" "Move to group`nEmail <b>"
[void](Pick (IdOf 'three' 'pinned') "Move to group`nNew group..." $null); Check 'Cancel changes nothing' (Pinned) 'loose,[Email <b> 1],three,[PowerShell 2],two,one'
[void](Pick (IdOf 'three' 'pinned') "Move to group`nNew group..." '  '); Check 'nor does an empty group' (Pinned) 'loose,[Email <b> 1],three,[PowerShell 2],two,one'
$v = View $p 'pinned'; Check 'the tab counts clips, the list counts rows' "$($v.tabs.pinned.count) $($v.total)" '4 6'
Check 'part of the list' (((View $p 'pinned' 2 2).rows | ForEach-Object { "$($_.heading)$($_.title)" }) -join ',') 'three,PowerShell'
[void](Pick (IdOf 'three' 'pinned') "Move to group`nNo group"); Check 'an emptied group goes away' (Pinned) 'three,loose,[PowerShell 2],two,one'
[void](Pick (IdOf 'three' 'pinned') "Move to group`nNew group..." 'No group'); Check 'a group may be called that' (Pinned) 'loose,[No group 1],three,[PowerShell 2],two,one'
[void](Pick (IdOf 'three' 'pinned') "Move to group`nPowerShell"); [void](Pick (IdOf 'three' 'pinned') 'Unpin'); [void]$p.Pin((IdOf 'three'), $true); Check 'unpinning takes it out of its group' (Pinned) 'three,loose,[PowerShell 2],two,one'

'== Folding'
Check 'fold' "$($p.Fold('powershell')) $(Pinned)" '{} three,loose,[PowerShell 2 folded]'
[void]$p.Search('one'); Check 'open while searching' (Pinned) '[PowerShell 1],one'; [void]$p.Fold('PowerShell'); Check 'a press then changes nothing' (Pinned) '[PowerShell 1],one'; [void]$p.Search('')
[void]$p.Filter('type', 'Plain text', $true); Check 'and while filtering' (Pinned) 'three,loose,[PowerShell 2],two,one'; [void]$p.Filter('type', '', $false)
Check 'folded again afterward' (Pinned) 'three,loose,[PowerShell 2 folded]'
[void]$p.Pause($false); $p.Stop(); $p = NewPanel; [void]$p.Start($folder); Check 'remembered after a restart' (Pinned) 'three,loose,[PowerShell 2 folded]'
Check 'names too' (((View $p).rows | Where-Object named).title) '<b>bold</b>'
$all = [IO.Directory]::GetFiles($folder, '*.dat', 'AllDirectories') | Where-Object { $x = [IO.File]::ReadAllBytes($_); [Text.Encoding]::UTF8.GetString($x) -match 'PowerShell|bold' -or [Text.Encoding]::Unicode.GetString($x) -match 'PowerShell|bold' }
Check 'and encrypted' @($all).Count 0
[void]$p.Fold('PowerShell'); Check 'open again' (Pinned) 'three,loose,[PowerShell 2],two,one'

'== The heading''s menu'
function PickGroup([string]$Group, [string]$Choose, $Typed = $null) { $script:choose = $Choose; $script:typed = $Typed; $script:asked = ''; $script:offered = $null; [void]$p.GroupMenu($Group); Pump { $script:offered }; $script:offered }
Check 'choices for a group' (PickGroup 'PowerShell' '') 'Rename...,Ungroup clips'
[void]$p.Fold('PowerShell'); [void](PickGroup 'PowerShell' 'Rename...' 'Scripts'); Check 'rename keeps it folded' "$($script:asked) $(Pinned)" 'Rename group/Group name:/PowerShell three,loose,[Scripts 2 folded]'; [void]$p.Fold('Scripts')
[void](PickGroup 'Scripts' 'Rename...' 'SCRIPTS'); Check 'a change of capitals only' (Pinned) 'three,loose,[SCRIPTS 2],two,one'
[void](Pick (IdOf 'three' 'pinned') "Move to group`nNew group..." 'Email'); [void](PickGroup 'SCRIPTS' 'Rename...' 'email'); Check 'renaming to another group joins it' (Pinned) 'loose,[Email 3],three,two,one'
[void](PickGroup 'Email' 'Ungroup clips'); Check 'ungrouping keeps every clip pinned' (Pinned) 'three,two,one,loose'
Check 'a group that is gone' "$(IsError $p.GroupMenu('Email')) $(IsError $p.Fold('Email'))" 'True True'

'== Clips shown as dots'
SendText $p 'Tr0ub4dor&3'; [void](Pick (View $p).rows[0].id ''); Check 'grayed' ($script:grayed -replace "`n", '>') 'Open,Open With...,Name...,Move to group>No group,Move to group>New group...'
$p.Stop()

'== Copied again, and long group names'
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder); SendText $p 'plain'
[void](Pick (IdOf 'plain') 'Name...' 'My name'); [void](Pick (IdOf 'My name' 'pinned') "Move to group`nNew group..." ('g' * 300))
$g = (View $p 'pinned').rows[0].heading; Check 'a group name is cut to 100 characters' $g.Length 100
$both = (Data @{ UnicodeText = 'plain'; 'Rich Text Format' = (Raw (Ascii '{\rtf1 x}')) }); Send $p $both
Check 'copied again, it keeps its name and group' (Pinned) "[$g 1],My name"
[void]$p.Filter('type', 'Plain text', $true); $n = (View $p).tabs.pinned.count; [void]$p.Filter('type', '', $false); Check 'and the type of what is saved' $n 1
[void]$p.Stop()

'== The box for typing a name'
$f = [ClipboardPanel.InputBox]::Make('Name this clip', 'Name:', 'now & then'); $box = $f.Controls | Where-Object { $_ -is [Windows.Forms.TextBox] }
Check 'what it shows' "$($f.Text) / $($box.Text) / $($box.MaxLength) / $($f.AcceptButton.Text) / $($f.CancelButton.Text) / $($f.TopMost)" 'Name this clip / now & then / 100 / OK / Cancel / True'
Check 'everything fits' (@($f.Controls | Where-Object { $_.Right -gt $f.ClientSize.Width -or $_.Bottom -gt $f.ClientSize.Height }).Count) 0; $f.Dispose()

'== The menu with groups, read without showing it'
$with = 'Pin', "Move`nA & B", "Move`nNew...", 'Delete'
Check 'a submenu, numbered in the order given' (MenuOf '' $with) '1 Pin,Move[2 A && B,3 New...],4 Delete'
Check 'one gray choice in it' (MenuOf '' $with @($false, $true, $false, $false)) '1 Pin,Move[-2 A && B,3 New...],4 Delete'
Check 'gray when every choice in it is' (MenuOf '' $with @($false, $true, $true, $false)) '1 Pin,-Move[-2 A && B,-3 New...],4 Delete'
Check 'a submenu at the end' (MenuOf '' @('Pin', "Move`nA")) '1 Pin,Move[2 A]'

if ($ShowMenus) {
'== A real menu with groups'
Add-Type -Namespace T2 -Name U -MemberDefinition '[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string t); [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr w, out uint p); [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr w, uint m, IntPtr a, IntPtr b);'
function RealMenu2([int[]]$Keys, [bool[]]$Gray) {
    $seen = @{ Looks = 0; At = 0 }; $t = New-Object Windows.Forms.Timer; $t.Interval = 60
    $t.add_Tick({
        $w = [IntPtr]::Zero; $mine = [uint32]0; $menu = [IntPtr]::Zero
        do { $w = [T2.U]::FindWindowEx([IntPtr]::Zero, $w, '#32768', $null); if ($w -ne [IntPtr]::Zero) { [void][T2.U]::GetWindowThreadProcessId($w, [ref]$mine); if ($mine -eq $PID) { $menu = $w } } } while ($w -ne [IntPtr]::Zero)
        if (++$seen.Looks -gt 60) { [ClipboardPanel.PopupMenu]::Close(); return }
        if ($menu -ne [IntPtr]::Zero -and $seen.At -lt $Keys.Count) { [void][T2.U]::PostMessage($menu, 0x100, [IntPtr]$Keys[$seen.At], [IntPtr]::Zero); $seen.At++ }
    }.GetNewClosure())
    $t.Start(); $r = [ClipboardPanel.PopupMenu]::Pick($null, [string[]]('Pin', "Move`nA & B", "Move`nNew...", 'Delete'), $Gray); $t.Dispose(); $r
}
$dn = 0x28; $rt = 0x27; $ok = 0x0D
Check 'the first choice in the submenu' (RealMenu2 $dn, $dn, $rt, $ok) 1
Check 'the second' (RealMenu2 $dn, $dn, $rt, $dn, $ok) 2
Check 'the one after the submenu' (RealMenu2 $dn, $dn, $dn, $ok) 3
Check 'a submenu with every choice gray does not open' (RealMenu2 @($dn, $dn, $rt, $ok, 0x1B, 0x1B) @($false, $true, $true, $false)) -1
}
