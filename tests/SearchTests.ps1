'== What a search finds'
$ix = New-Object ClipboardPanel.Index
function Finds([string]$Words, $Clip) { $q = New-Object ClipboardPanel.Query; $q.Words = $Words; $q.Matches($Clip, $ix, [DateTime]::Now) }
function Known([string]$Text) { $c = NewClip $Text.Substring(0, [Math]::Min(20, $Text.Length)); $ix.Put($c, (NewPayload $Text)); $c }
$room = Known 'Printer in Room 114 is jammed'
Check 'every word, in any order' (Finds 'room printer' $room) $true
Check 'one word missing' (Finds 'room scanner' $room) $false
Check 'part of a word' (Finds 'rint' $room) $true
Check 'capitals' (Finds 'ROOM jAmMeD' $room) $true
Check 'blank finds everything' "$(Finds '' $room) $(Finds "  `t " $room)" 'True True'
$odd = Known 'copy C:\Temp\*.log [draft] 50% (a|b) ^$ .+'
foreach ($w in '*', '[draft]', '\', '50%', '(a|b)', '^$', '.+') { Check "odd characters: $w" "$(Finds $w $odd) $(Finds $w $room)" 'True False' }
$near = Known (('x' * 9985) + ' near' + ('y' * 30) + ' farther')
Check 'near the 10,000th character' "$(Finds 'near' $near) $(Finds 'farther' $near)" 'True False'
$file = NewClip 'report.zip' 'File'; $ix.Put($file, (New-Object ClipboardPanel.Payload)); $fp = New-Object ClipboardPanel.Payload
$fp.Formats['files'] = [Text.Encoding]::Unicode.GetBytes((@('C:\made up\Budget 2026\report.zip') -join "`n")); $ix.Put($file, $fp)
Check 'a file by its ending' (Finds '.zip' $file) $true
Check 'a file by its folder' (Finds 'budget made' $file) $true
$pic = NewClip 'Picture' 'Image'; $pic.Detail = '1000 x 500'; $ix.Put($pic, $null)
Check 'a picture by what it is called' "$(Finds 'picture' $pic) $(Finds 'room' $pic)" 'True False'
$secret = Known 'Tr0ub4dor&3'; $secret.SecretUntil = [DateTime]::UtcNow.AddMinutes(1)
Check 'a password-like clip is never found by typing' "$(Finds 'tr0' $secret) $(Finds ([string][char]0x2022) $secret) $(Finds '' $secret)" 'False False True'
$secret.SecretUntil = $null; Check 'until it is kept' (Finds 'tr0' $secret) $true
$ix.Remove($room.Id); Check 'forgotten when removed' (Finds 'room' $room) $false
$words = 'alpha bravo charlie delta echo foxtrot golf hotel india juliet '
function Fill([int]$Chars) { $script:ix = New-Object ClipboardPanel.Index; $t = ($words * [Math]::Ceiling($Chars / $words.Length)).Substring(0, $Chars); $p = NewPayload $t; $script:many = 1..2000 | ForEach-Object { $c = NewClip "c$_"; $ix.Put($c, $p); $c } }
function Best { $q = New-Object ClipboardPanel.Query; $q.Words = 'printer zebra'; $l = [ClipboardPanel.Clip[]]$many; (1..5 | ForEach-Object { $t = [Diagnostics.Stopwatch]::StartNew(); [void]$q.Find($l, $ix, [DateTime]::Now); $t.Elapsed.TotalMilliseconds } | Measure-Object -Minimum).Minimum }
Fill 10000; $ms = Best; Check "2,000 long clips under 150 ms ($([int]$ms) ms)" ($ms -lt 150) $true
Fill 300; $ms = Best; Check "2,000 ordinary clips under 20 ms ($([int]$ms) ms)" ($ms -lt 20) $true

'== Searching the panel'
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder)
SendText $p 'Printer in Room 114'; SendText $p 'lunch menu'; SendText $p 'printer queue'; Send $p (Data @{ FileDrop = [string[]]('C:\made up\printer\guide.pdf') })
[void]$p.Pin((View $p).rows[0].id, $true); SendText $p 'printer toner'
$v = View $p; Check 'not searching' "$($v.searching) $($v.total)" 'False 3'
$was = $p.Version(); Check 'search' $p.Search('printer') '{}'
Check 'the page is told to look again' ($p.Version() -ne $was) $true
$v = View $p; Check 'only matches' "$(Titles2 $p) $($v.total) $($v.searching)" 'printer toner,Printer in Room 114 2 True'
Check 'each tab counts its matches' "$($v.tabs.text.count) $($v.tabs.media.count) $($v.tabs.files.count) $($v.tabs.pinned.count)" '2 0 1 1'
SendText $p 'printer ink'; SendText $p 'dinner'; Check 'new copies are searched too' (Titles2 $p) 'printer ink,printer toner,Printer in Room 114'
SendText $p 'Pr1nter!pass'; [void]$p.Search('pr1nter'); Check 'dots are not found' (View $p).total 0
[void]$p.Search(''); $id = (View $p).rows[0].id; [void]$p.Keep($id); [void]$p.Search('pr1nter'); Check 'kept ones are' (Titles2 $p) 'Pr1nter!pass'
[void]$p.Delete($id); Check 'deleted ones are not' (View $p).total 0
[void]$p.Search('   '); Check 'blank brings everything back' "$((View $p).total) $((View $p).searching)" '5 False'
[void]$p.Search('printer'); $p.Stop()

$p = NewPanel; [void]$p.Start($folder); Check 'a restart forgets the search' "$((View $p).searching) $((View $p).total)" 'False 5'
[void]$p.Search('room 114'); Pump { -not (View $p).reading }
Check 'saved clips are read again after a restart' "$(Titles2 $p) $((View $p).reading)" 'Printer in Room 114 False'
[void]$p.Search('made guide'); Check 'and files' (View $p).tabs.files.count 1
$p.Stop()
$bytes = [IO.Directory]::GetFiles($folder, '*', 'AllDirectories') | Where-Object { [Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes($_)) -match 'made guide' -or [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($_)) -match 'made guide' }
Check 'what was typed is never saved' @($bytes).Count 0
$one = [IO.Directory]::GetFiles("$folder\clips", '*.dat')[0]; [IO.File]::WriteAllBytes($one, [byte[]](1, 2, 3))
$p = NewPanel; [void]$p.Start($folder); Pump { -not (View $p).reading }; Check 'a clip that cannot be read is skipped' "$((View $p).reading) $((View $p).notice)" 'False '
$p.Stop()
