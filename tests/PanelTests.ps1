'== The functions the page calls'
$folder = NewFolder
$p = NewPanel
Check 'start' $p.Start($folder) '{}'
Check 'start twice' $p.Start($folder) '{}'
Check 'empty' (View $p).total 0
SendText $p 'first'; SendText $p 'second'
Check 'recorded, newest first' (Titles2 $p) 'second,first'
Send $p (Data @{ Bitmap = (Colored 60 40) }); Send $p (Data @{ FileDrop = [string[]]('C:\none\a.pdf') })
Check 'media tab' (Titles2 $p 'media') 'Picture'
Check 'files tab' (Titles2 $p 'files') 'a.pdf'
$v = View $p
Check 'counts' "$($v.tabs.text.count) $($v.tabs.media.count) $($v.tabs.files.count) $($v.tabs.pinned.count)" '2 1 1 0'
Check 'part of a list' ((View $p 'text' 1 1).rows.title) 'first'
$img = (View $p 'media').rows[0]
Check 'has a thumbnail' $img.thumb $true
Check 'thumbnail address' $p.Thumb($img.id).Substring(0, 22) 'data:image/png;base64,'
Check 'no thumbnail address for text' $p.Thumb($v.rows[0].id) ''

$q = NewPanel
Check 'a second panel says so' ($q.Start($folder) | ConvertFrom-Json).error 'Your clips are open in the Clipboard Panel gadget. Close the gadget, and they''ll show here'
$script:reads = 0; $q.Recorder.Changed(); Pump { $false } 1
Check 'and records nothing' $script:reads 0
$q.Stop()

$first = $v.rows[1].id
Check 'copy' $p.Copy($first) '{}'
Check 'copy puts it on the clipboard' $script:written.GetData('UnicodeText', $false) 'first'
Check 'copy moves it to the top' (Titles2 $p) 'first,second'
$before = (View $p).arrivals; $script:incoming = $script:written; $p.Recorder.Changed(); Pump { $false } 1
Check 'its own copy is not recorded' (View $p).arrivals $before
$script:incoming = 'busy'
Check 'copy while the clipboard is locked' (IsError $p.Copy($first)) $true
Check 'says why' (View $p).notice 'Another program was using the clipboard'
[void]$p.Pin($first, $true)
Check 'pin' (Titles2 $p 'pinned') 'first'
[void]$p.Pin($first, $false)
Check 'unpin' (Titles2 $p) 'first,second'
$before = $p.Version()
foreach ($bad in 'nope', '..\list') { Check "bad id: $bad" ((IsError $p.Copy($bad)) -and (IsError $p.Pin($bad, $true)) -and (IsError $p.Keep($bad)) -and (IsError $p.Delete($bad))) $true }
Check 'bad ids change nothing' (Titles2 $p) 'first,second'
Check 'bad tab' (IsError $p.View('nope', 0, 5)) $true

'== New clips, pause and notices'
function Arrived { $v = View $p; "$($v.arrivals) $($v.arrivedIn)" }
$n = (View $p).arrivals
SendText $p 'third'; Check 'says a new clip came, and where' (Arrived) "$($n + 1) text"
Send $p (Data @{ FileDrop = [string[]]('C:\none\b.pdf') }); Check 'in another tab' (Arrived) "$($n + 2) files"
$id = (View $p).rows[0].id; [void]$p.Pin($id, $true); SendText $p 'third'; Check 'copying a pinned clip again' (Arrived) "$($n + 3) pinned"
[void]$p.Pin($id, $false); [void]$p.Copy($id); Check 'clicks in the panel are not new clips' (Arrived) "$($n + 3) pinned"
[void]$p.Pause($true)
$script:incoming = (Data @{ UnicodeText = 'while paused' }); $p.Recorder.Changed(); Pump { $false } 1
Check 'paused' (View $p).paused $true
Check 'nothing recorded while paused' (Titles2 $p) 'third,first,second'
$p.Stop()
$p = NewPanel; [void]$p.Start($folder)
Check 'clips are back after a restart' (Titles2 $p) 'third,first,second'
Check 'still paused after a restart' (View $p).paused $true
[void]$p.Pause($false); SendText $p 'after'; Check 'recording again' (Titles2 $p) 'after,third,first,second'
Check 'thumbnail after a restart' $p.Thumb((View $p 'media').rows[0].id).StartsWith('data:') $true

Send $p (Data @{ UnicodeText = 'a' * (25MB + 1) }); Check 'too large' (View $p).notice 'Too large to keep'
$p.ClockShift = [TimeSpan]::FromSeconds(9); $p.Tick(); Check 'still showing at 9 seconds' (View $p).notice 'Too large to keep'
$p.ClockShift = [TimeSpan]::FromSeconds(12); $p.Tick(); Check 'notice goes after 10 seconds' (View $p).notice ''
$p.ClockShift = [TimeSpan]::Zero
$script:reads = 0; Send $p 'busy'
Check 'locked clipboard: 5 tries' $script:reads 5
Check 'locked clipboard: notice' (View $p).notice 'Another program was using the clipboard'
SendText $p 'next'; Check 'the next copy is recorded' (View $p).rows[0].title 'next'

'== Passwords'
$pw = 'Tr0ub4dor&3'
SendText $p $pw
$r = (View $p).rows[0]
Check 'dots' "$($r.secret) $($r.title)" ('True ' + ([string][char]0x2022 * 12))
Check 'seconds left' ($r.secondsLeft -ge 57 -and $r.secondsLeft -le 60) $true
Check 'never in what the page gets' ($p.View('text', 0, 60).Contains('ub4dor')) $false
[void]$p.Copy($r.id)
Check 'copies the real text' $script:written.GetData('UnicodeText', $false) $pw
Check 'marked private when copied' ([ClipboardPanel.Rules]::IsPrivate($script:written)) $true
SendText $p 'later'; Pump { $false } 1
Check 'not on disk' (Test-Path "$folder\clips\$($r.id).dat") $false
$s2 = NewFolder; [void](New-Item -ItemType Directory $s2); Copy-Item "$folder\list.dat" $s2
$st = New-Object ClipboardPanel.Store $s2; Check 'not in the saved list' (($st.Load().Clips | ForEach-Object Title) -contains $pw) $false; $st.Dispose()
$p.ClockShift = [TimeSpan]::FromSeconds(61); $p.Tick()
Check 'gone after a minute' ((View $p).rows.id -contains $r.id) $false
$p.ClockShift = [TimeSpan]::Zero
SendText $p $pw; $id = (View $p).rows[0].id; [void]$p.Keep($id)
Check 'keep shows it' "$((View $p).rows[0].title) $((View $p).rows[0].secret)" "$pw False"
SendText $p 'Another1!'; $id2 = (View $p).rows[0].id; [void]$p.Pin($id2, $true)
$p.Stop(); $p = NewPanel; [void]$p.Start($folder)
Check 'kept after a restart' (View $p).rows[0].title $pw
[void]$p.Copy($id); Check 'and still copies' $script:written.GetData('UnicodeText', $false) $pw
Check 'a pinned one is kept too' (Titles2 $p 'pinned') 'Another1!'
[void]$p.Copy($id2); Check 'and copies' $script:written.GetData('UnicodeText', $false) 'Another1!'

'== Same text, new formatting'
Send $p (Data @{ UnicodeText = 'styled'; 'Rich Text Format' = (Raw (Ascii '{\rtf1 one}')) }); $id = (View $p).rows[0].id
Send $p (Data @{ UnicodeText = 'styled'; 'Rich Text Format' = (Raw (Ascii '{\rtf1 two}')) })
[void]$p.Copy($id); Check 'the newest formatting is used' ([Text.Encoding]::UTF8.GetString($script:written.GetData('Rich Text Format', $false).ToArray())) "{\rtf1 two}`0"
[void]$p.Pin($id, $true); SendText $p 'styled'
[void]$p.Copy($id); Check 'a pinned clip keeps its own' $script:written.GetDataPresent('Rich Text Format', $false) $true
foreach ($a in @(1, 'Cancel'), @(-1, 'closing the question')) {
    $script:question = $null; $script:answer = $a[0]; [void]$p.Delete($id); Pump { $script:question }
    Check "deleting a pinned clip asks first, and $($a[1]) keeps it" "$($script:question) $((View $p 'pinned').rows.id -contains $id)" 'Delete this pinned clip? Delete,Cancel True'
}
$script:answer = 0; [void]$p.Delete($id); Pump { (View $p 'pinned').rows.id -notcontains $id }
Check 'yes deletes' ((View $p 'pinned').rows.id -contains $id) $false
$p.Stop(); Check 'deleted from disk' (Test-Path "$folder\clips\$id.dat") $false

'== Stopping while a save is slow'
$slow = NewFolder; $x = NewPanel; [void]$x.Start($slow); SendText $x 'one'; Pump { Test-Path "$slow\list.dat" } 3
$hold = [IO.File]::Open("$slow\list.dat", 'Open', 'Read', 'None')
SendText $x 'two'; $t = [Diagnostics.Stopwatch]::StartNew(); $x.Stop(); $hold.Dispose()
Check 'stop never waits much over 3 seconds' ($t.Elapsed.TotalSeconds -lt 4) $true
Pump { -not (IsError $x.Start($slow)) } 5
Check 'the panel opens again afterward' (IsError $x.View('text', 0, 5)) $false
$x.Stop()

'== The right-click menu'
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder); SendText $p 'one'; SendText $p 'two'
function RightClick([string]$Id, [string]$Choose) { $script:choose = $Choose; $script:offered = $null; $r = $p.Menu($Id); $script:early = $script:offered; Pump { $script:offered }; $r }
$id = (View $p).rows[0].id
Check 'menu' (RightClick $id '') '{}'
Check 'opens after the click is finished, not during it' ($null -eq $script:early) $true
Check 'choices' "$($script:offered) / $($script:grayed)" "Open,Open With...,Copy,Copy as plain text,Pin,Name...,Move to group`nNo group,Move to group`nNew group...,Delete / Move to group`nNo group"
Check 'choosing nothing changes nothing' (Titles2 $p) 'two,one'
[void](RightClick $id 'Pin'); Check 'Pin' "$(Titles2 $p) / $(Titles2 $p 'pinned')" 'one / two'
[void](RightClick $id 'Unpin'); Check 'choices for a pinned clip' $script:offered "Open,Open With...,Copy,Copy as plain text,Unpin,Name...,Move to group`nNo group,Move to group`nNew group...,Delete"
Check 'Unpin' "$(Titles2 $p) / $(Titles2 $p 'pinned')" 'two,one / '
[void](RightClick $id 'Delete'); Check 'Delete' (Titles2 $p) 'one'
$id = (View $p).rows[0].id; [void]$p.Pin($id, $true)
$script:question = $null; $script:answer = 1; [void](RightClick $id 'Delete')
Check 'Delete on a pinned clip asks, and Cancel keeps it' "$($script:question) $(Titles2 $p 'pinned')" 'Delete this pinned clip? Delete,Cancel one'
$script:answer = 0; [void](RightClick $id 'Delete'); Check 'and Delete deletes it' (Titles2 $p 'pinned') ''
SendText $p 'Tr0ub4dor&3'; $id = (View $p).rows[0].id
[void](RightClick $id 'Keep'); Check 'choices for a password-like clip' "$($script:offered) / $($script:grayed)" "Keep,Open,Open With...,Copy,Copy as plain text,Pin,Name...,Move to group`nNo group,Move to group`nNew group...,Delete / Open,Open With...,Name...,Move to group`nNo group,Move to group`nNew group..."
Check 'Keep' "$((View $p).rows[0].secret) $(Titles2 $p)" 'False Tr0ub4dor&3'
Check 'the menu, read without showing it' (MenuOf '' @('Pin', 'Delete')) '1 Pin,2 Delete'
Check 'a grayed choice' (MenuOf '' @('Pin', 'Delete') @($true, $false)) '-1 Pin,2 Delete'
Check 'a question on top is not a choice' (MenuOf 'Sure?' @('Delete', 'Cancel')) '-0 Sure?,line,1 Delete,2 Cancel'
if ($ShowMenus) {
Add-Type -Namespace T -Name U -MemberDefinition '[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string t); [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr w, out uint p); [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr w, uint m, IntPtr a, IntPtr b); [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr w, uint m, IntPtr a, IntPtr b); [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetMenuString(IntPtr m, uint i, System.Text.StringBuilder s, int n, uint f);'
# Opens the real menu for a moment, reads it, and presses keys in it. Only this script's own menu is touched.
function RealMenu([int[]]$Keys, [string]$Title, [bool[]]$Gray) {
    $seen = $script:realMenu = @{ Words = ''; Looks = 0 } # a closure can't set script variables
    $t = New-Object Windows.Forms.Timer; $t.Interval = 30
    $t.add_Tick({
        $w = [IntPtr]::Zero; $mine = [uint32]0
        do { $w = [T.U]::FindWindowEx([IntPtr]::Zero, $w, '#32768', $null); if ($w -ne [IntPtr]::Zero) { [void][T.U]::GetWindowThreadProcessId($w, [ref]$mine) } } while ($w -ne [IntPtr]::Zero -and $mine -ne $PID)
        if ($w -eq [IntPtr]::Zero) { if (++$seen.Looks -gt 60) { [ClipboardPanel.PopupMenu]::Close() }; return }
        $t.Stop(); $m = [T.U]::SendMessage($w, 0x1E1, [IntPtr]::Zero, [IntPtr]::Zero) # MN_GETHMENU
        $seen.Words = (0..3 | ForEach-Object { $s = New-Object Text.StringBuilder 50; [void][T.U]::GetMenuString($m, $_, $s, 50, 0x400); "$s" }) -join ','
        foreach ($k in $Keys) { [void][T.U]::PostMessage($w, 0x100, [IntPtr]$k, [IntPtr]::Zero) }
    }.GetNewClosure())
    $t.Start(); $r = [ClipboardPanel.PopupMenu]::Pick($Title, [string[]]('Pin', 'Delete'), $Gray); $t.Dispose(); $r
}
Check 'real menu: first choice' (RealMenu 0x28, 0x0D) 0
Check 'real menu: its words' $script:realMenu.Words 'Pin,Delete,,'
Check 'real menu: second choice' (RealMenu 0x28, 0x28, 0x0D) 1
Check 'real menu: Esc chooses nothing' (RealMenu 0x1B) -1
Check 'real menu with a question: the question is not a choice' (RealMenu 0x28, 0x0D, 0x1B 'Sure?') -1
Check 'real menu with a question: its words' $script:realMenu.Words 'Sure?,,Pin,Delete'
Check 'real menu with a question: last choice' (RealMenu 0x26, 0x0D 'Sure?') 1
Check 'real menu: a grayed choice does nothing' (RealMenu 0x28, 0x0D, 0x1B '' @($true, $false)) -1
Check 'real menu: the one after it still works' (RealMenu 0x28, 0x28, 0x0D '' @($true, $false)) 1
}
Check 'menu for a clip that is gone' (IsError $p.Menu('nope')) $true
[void]$p.Menu($id); $script:offered = $null; $p.Stop(); Pump { $false } 1
Check 'no menu after the gadget closes' ($null -eq $script:offered) $true

'== The rest of the menu'
function Choices([string]$Id) { [void](RightClick $Id ''); (($script:grayed -split ',') | Where-Object { $_ -notlike 'Move to group*' }) -join ',' }
$work = NewFolder; [void](New-Item -ItemType Directory "$work\A folder"); [IO.File]::WriteAllText("$work\a.pdf", 'x'); [IO.File]::WriteAllText("$work\b.pdf", 'x')
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder)
Send $p (Data @{ UnicodeText = 'styled'; 'Rich Text Format' = (Raw (Ascii '{\rtf1 one}')); 'HTML Format' = (Raw (Ascii '<b>one</b>')) }); $id = (View $p).rows[0].id
[void](RightClick $id 'Copy as plain text'); Check 'plain text only, and marked as our own' ((($script:written.GetFormats($false) | Sort-Object) -join ',') + ' ' + $script:written.GetData('UnicodeText', $false)) 'ClipboardPanel.Id,UnicodeText styled'
$script:written = $null; [void](RightClick $id 'Copy'); Check 'Copy keeps the formatting' $script:written.GetDataPresent('Rich Text Format', $false) $true
Clear-Noted; [void](RightClick $id 'Open'); Pump { Noted }; Check 'Open' ((Noted) -like 'run *\open\*\Clip.txt') $true
Clear-Noted; [void](RightClick $id 'Open With...'); Pump { Noted }; Check 'Open With... on text uses a temporary copy' ((Noted) -like 'ask *\open\*\Clip.txt') $true
Send $p (Data @{ FileDrop = [string[]]("$work\a.pdf") }); $id = (View $p 'files').rows[0].id
Check 'one file: nothing grayed' (Choices $id) ''
Clear-Noted; [void](RightClick $id 'Open With...'); Pump { Noted }; Check 'Open With... on a file uses the file itself' (Noted) "ask $work\a.pdf"
Send $p (Data @{ FileDrop = [string[]]("$work\a.pdf", "$work\b.pdf") }); $id = (View $p 'files').rows[0].id
Check 'several files' (Choices $id) 'Open With...'
[void](RightClick $id 'Copy as plain text'); Check 'files as plain text: one location per line' $script:written.GetData('UnicodeText', $false) "$work\a.pdf`r`n$work\b.pdf"
Check 'and nothing else' $script:written.GetDataPresent('FileDrop', $false) $false
Send $p (Data @{ FileDrop = [string[]]("$work\A folder") }); Check 'a folder' (Choices (View $p 'files').rows[0].id) 'Open With...'
Send $p (Data @{ FileDrop = [string[]]("$work\none.pdf") }); $id = (View $p 'files').rows[0].id; Pump { (View $p 'files').rows[0].gone }
Check 'a missing file' (Choices $id) 'Open With...'
Send $p (Data @{ Bitmap = (Colored 30 20) }); $id = (View $p 'media').rows[0].id
Check 'a picture' (Choices $id) 'Copy as plain text'
Clear-Noted; [void](RightClick $id 'Open With...'); Pump { Noted }; Check 'Open With... on a picture uses a temporary copy' ((Noted) -like 'ask *\open\*\Clip.png') $true
Check 'plain text of a picture is refused' (IsError $p.CopyPlain($id)) $true
SendText $p 'https://example.com/a?b=1'; $id = (View $p).rows[0].id; $p.Opener.Browsers = { [ClipboardPanel.Browser[]]@((New-Object ClipboardPanel.Browser 'One', 'C:\one.exe'), (New-Object ClipboardPanel.Browser 'Two', 'C:\two.exe')) }
$script:question = $null; $script:answer = 1; Clear-Noted; [void](RightClick $id 'Open With...'); Pump { Noted }
Check 'Open With... on a link lists the browsers' $script:question 'Open With One,Two'
Check 'and uses the chosen one' (Noted) 'with C:\two.exe https://example.com/a?b=1'
$p.Opener.Browsers = { , [ClipboardPanel.Browser[]]@() }; Check 'no browsers: grayed' (Choices $id) 'Open With...'
SendText $p 'Tr0ub4dor&3'; $id = (View $p).rows[0].id; Clear-Noted
Check 'password-like clips are never opened' ((IsError $p.Open($id)) -and (IsError $p.OpenWith($id))) $true
[void]$p.CopyPlain($id); Check 'a plain copy of one is still marked private' ([ClipboardPanel.Rules]::IsPrivate($script:written)) $true
Pump { $false } 1; Check 'nothing ran' (Noted) ''
$p.Stop()

'== Times'
$local = [DateTime]::new(2026, 12, 26, 15, 41, 0)
$w = [ClipboardPanel.Panel]
Check 'today' $w::When($local, $local.AddHours(2)) '3:41 PM'
Check 'yesterday' $w::When($local, $local.AddHours(9)) 'Yesterday'
Check 'earlier' $w::When($local.AddDays(-9), $local) 'Dec 17, 3:41 PM'
Check 'another year' $w::When($local.AddYears(-1), $local) 'Dec 26, 2025'

'== Trouble'
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder)
$big = (Data @{ Bitmap = (Colored 5120 1440) })
$script:incoming = $big; $before = $p.Version()
$p.Recorder.Changed(); $slowest = 0
$t = [Diagnostics.Stopwatch]::StartNew()
while ($p.Version() -eq $before -and $t.Elapsed.TotalSeconds -lt 15) { $one1 = [Diagnostics.Stopwatch]::StartNew(); [Windows.Forms.Application]::DoEvents(); [void]$p.Version(); $slowest = [Math]::Max($slowest, $one1.ElapsedMilliseconds); Start-Sleep -Milliseconds 5 }
Check "big screenshot: longest wait $slowest ms, under 150" ($slowest -lt 150) $true
Check 'big screenshot is recorded' (View $p 'media').rows[0].detail '5120 x 1440'
$t.Restart(); [void]$p.Copy((View $p 'media').rows[0].id); "      copying it back took $($t.ElapsedMilliseconds) ms"
$script:incoming = (Data @{ Bitmap = (Colored 3000 1000) }); $p.Recorder.Changed(); $script:reads = 0; Pump { $script:reads -gt 0 }
$p.Stop()
$p = NewPanel; [void]$p.Start($folder)
Check 'stopping right after a copy still saves it' (View $p 'media').rows[0].detail '3000 x 1000'
SendText $p 'has a file'; $id = (View $p).rows[0].id; SendText $p 'no file'; $lost = (View $p).rows[0].id; $p.Stop()
[IO.File]::Delete("$folder\clips\$lost.dat")
$p = NewPanel; [void]$p.Start($folder)
Check 'a clip whose file is gone is skipped' (Titles2 $p) 'has a file'
[IO.File]::WriteAllBytes("$folder\clips\$id.dat", [byte[]](1..9))
Check 'a damaged clip gives an error' (IsError $p.Copy($id)) $true
Check 'and says so' (View $p).notice "This clip can't be read"
$p.Stop(); $p.Stop()
Check 'after stopping' (IsError $p.View('text', 0, 5)) $true
[IO.File]::WriteAllBytes("$folder\list.dat", [byte[]](1..9)); [IO.File]::WriteAllBytes("$folder\list.bak", [byte[]](1..9))
$p = NewPanel; [void]$p.Start($folder)
Check 'unreadable list: says so' ((View $p).notice -like '*set aside*') $true
$p.Stop()
Check 'unusable folder' (IsError (NewPanel).Start("$folder\list.dat.bad")) $true

$ptr = [Runtime.InteropServices.Marshal]::GetIDispatchForObject($p); Check 'usable from script' ($ptr -ne [IntPtr]::Zero) $true
[void][Runtime.InteropServices.Marshal]::Release($ptr)
Check 'class id' ([ClipboardPanel.Panel]).GUID.ToString() 'a4e0c6d1-53b7-4f0e-8a2b-91d7c35e6f28'

'== Starting with many clips'
$folder = NewFolder; $store = New-Object ClipboardPanel.Store $folder
$many = 1..300 | ForEach-Object { $c = NewClip "made up $_"; $c.LastCopied = [DateTime]::UtcNow.AddMinutes(-$_); $store.SaveClip($c.Id, (NewPayload "made up $_"), $null); $c }
$many[7].PinnedAt = [DateTime]::UtcNow; foreach ($n in 5, 7) { $store.Delete($many[$n].Id) }
$store.SaveList((StateOf $many)); $store.Dispose(); $store = $null
$best = [int]::MaxValue; foreach ($try in 1..3) { $p = NewPanel; $t = [Diagnostics.Stopwatch]::StartNew(); $said = $p.Start($folder); $best = [Math]::Min($best, [int]$t.ElapsedMilliseconds); $v = View $p; $p.Stop() }
Check "300 clips open quickly ($best ms)" ($said -eq '{}' -and $best -lt 150) $true
Check 'one without its file is left out, unless it is pinned' "$($v.tabs.text.count) $($v.tabs.pinned.count)" '298 1'
$p = NewPanel; [void]$p.Start($folder); $t = [Diagnostics.Stopwatch]::StartNew(); $p.Stop(); $ms = [int]$t.ElapsedMilliseconds
$p = NewPanel; [void]$p.Start($folder); $v = View $p; $p.Stop()
Check 'closing while the saved clips are still being read' "$($ms -lt 1000) $($v.tabs.text.count) $($v.tabs.pinned.count)" 'True 298 1'

'== Saved clips that can''t be reached or written'
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder); SendText $p 'first one'; SendText $p 'second one'; $p.Stop()
$before = (Get-FileHash "$folder\list.dat").Hash; [IO.Directory]::Move("$folder\clips", "$folder\away"); [void](cmd /c mklink /J "$folder\clips" "$folder\nowhere")
$p = NewPanel; Check 'the clips can''t be reached at the start: says so' (IsError $p.Start($folder)) $true; $p.Stop()
Check 'the list isn''t made shorter, and nothing stays locked' "$((Get-FileHash "$folder\list.dat").Hash -eq $before) $(Test-Path "$folder\panel.lock")" 'True False'
[IO.Directory]::Delete("$folder\clips"); [IO.Directory]::Move("$folder\away", "$folder\clips")
[void]$p.Start($folder); Check 'once they can be reached, they''re all there' (Titles2 $p) 'second one,first one'
[IO.Directory]::Move("$folder\clips", "$folder\away"); SendText $p 'not written'; SendText $p 'Made-Up#Pass1'
Check 'a clip that can''t be written: says so, and it can be used' "$((View $p).notice -like "Couldn't save*") $(IsError $p.Copy((View $p).rows[1].id))" 'True False'
[IO.Directory]::Move("$folder\away", "$folder\clips"); $p.ClockShift = [TimeSpan]::FromSeconds(31); $p.Tick()
Pump { @(Get-ChildItem "$folder\clips\*.dat").Count -ge 3 }; Check 'it''s written later, but a password-like clip never is' @(Get-ChildItem "$folder\clips\*.dat").Count 3
Pump { -not (View $p).notice }; Check 'and then the message goes away' (View $p).notice ''
[IO.Directory]::Move("$folder\clips", "$folder\away"); SendText $p 'written on closing'; [IO.Directory]::Move("$folder\away", "$folder\clips"); $p.Stop()
$p = NewPanel; [void]$p.Start($folder); Check 'closing writes what''s left' (Titles2 $p) 'written on closing,not written,second one,first one'; $p.Stop()
Add-Type 'public class Stubborn : System.IDisposable { public void Dispose() { throw new System.Exception("made up"); } }'
$p = NewPanel; $p.Recorder.Listen = { param($changed, $front) New-Object Stubborn }; [void]$p.Start($folder); SendText $p 'the last one'; $p.Stop()
Check 'if a step of closing fails, the rest is still done' (Test-Path "$folder\panel.lock") $false
$p = NewPanel; [void]$p.Start($folder); Check 'and nothing is lost (the clock was put 31 seconds ahead above)' (Titles2 $p) 'written on closing,the last one,not written,second one,first one'; $p.Stop()
