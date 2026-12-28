'== What opens'
$folder = NewFolder; $work = NewFolder; [void](New-Item -ItemType Directory "$work\A folder", "$work\fake.mp3")
$o = New-Object ClipboardPanel.Opener; $o.Folder = "$folder\open"; Standing-In $o
function Opened($Formats) { Clear-Noted; $c = ReadCopy (Data $Formats); try { $o.Open($c.Clip, $c.Payload) } catch { return "refused: $($_.Exception.InnerException.Message)" }; Noted }
function OpenedFiles([string[]]$Paths) { Opened @{ FileDrop = $Paths } }
$words = "Caf$([char]0xE9) $([char]::ConvertFromUtf32(0x1F5A8))`r`n`ttwo`nthree "
$r = Opened @{ UnicodeText = $words }; $file = $r.Substring(4)
Check 'text runs a temporary copy' ($r -match '^run .*\\open\\[0-9a-f]{32}\\Clip\.txt$') $true
Check 'with exactly the same text' ([IO.File]::ReadAllText($file) -ceq $words) $true
Check 'that says it is UTF-8' ([IO.File]::ReadAllBytes($file)[0..2] -join ',') '239,187,191'
$r = Opened @{ Bitmap = (Colored 60 40) }
Check 'a picture runs a temporary copy' ($r -match '^run .*\\open\\[0-9a-f]{32}\\Clip\.png$') $true
Check 'the same picture' (PngSize ([IO.File]::ReadAllBytes($r.Substring(4)))) '60x40'
Check 'a link runs as itself' (Opened @{ UnicodeText = ' https://example.com/a?b=1 ' }) 'run https://example.com/a?b=1'
Check 'a quote in a link cannot add to the command' ((Opened @{ UnicodeText = 'https://example.com/"--flag"' }).Contains('"')) $false
Check 'an audio file' (OpenedFiles 'C:\made up\song.mp3') 'run C:\made up\song.mp3'
Check 'a picture file' (OpenedFiles 'C:\made up\a, b.JPG') 'run C:\made up\a, b.JPG'
Check 'a PDF is only shown' (OpenedFiles 'C:\made up\a.pdf') 'show C:\made up\a.pdf'
Check 'a program is only shown' (OpenedFiles 'C:\made up\report.pdf.exe') 'show C:\made up\report.pdf.exe'
foreach ($x in 'bat', 'lnk', 'ps1', 'html', 'svg', 'mp3.exe', 'url') { Check "never run: .$x" (OpenedFiles "C:\made up\a.$x") "show C:\made up\a.$x" }
Check 'a folder' (OpenedFiles "$work\A folder") "show $work\A folder"
Check 'a folder named like a song' (OpenedFiles "$work\fake.mp3") "show $work\fake.mp3"
Check 'several songs' (OpenedFiles 'C:\made up\1.mp3', 'C:\made up\2.mp3') 'show C:\made up\1.mp3'
Check 'files and folders together' (OpenedFiles 'C:\made up\1.mp3', "$work\A folder") 'show C:\made up\1.mp3'
Check 'the first is missing: the next one is shown' (OpenedFiles 'C:\none\1.mp3', 'C:\made up\2.mp3') 'show C:\made up\2.mp3'
Check 'all missing' (OpenedFiles 'C:\none\1.mp3') "refused: Can't find this file"
Check 'a location that is not a full one' (OpenedFiles 'song.mp3') "refused: Can't find this file"
foreach ($x in 'file:///C:/Windows/notepad.exe', 'javascript:alert(1)', 'ms-settings:display', 'C:\Windows\notepad.exe') { Check "text, not run: $x" ((Opened @{ UnicodeText = $x }) -like 'run *\Clip.txt') $true }
$before = @(Get-ChildItem $o.Folder).Count
Check 'password-like' (Opened @{ UnicodeText = 'Tr0ub4dor&3' }) 'refused: Keep this clip before opening it'
Check 'and no file is made' @(Get-ChildItem $o.Folder).Count $before

'== Temporary copies'
$now = [DateTime]::UtcNow
$old = (Opened @{ UnicodeText = 'old' }).Substring(4); $new = (Opened @{ UnicodeText = 'new' }).Substring(4); $busy = (Opened @{ UnicodeText = 'busy' }).Substring(4); $own = (Opened @{ UnicodeText = 'own' }).Substring(4)
foreach ($f in $old, $busy, $own) { [IO.Directory]::SetCreationTimeUtc((Split-Path $f), $now.AddHours(-25)) }
[IO.File]::WriteAllText("$(Split-Path $own)\Saved by me.txt", 'x'); [void](New-Item -ItemType Directory "$($o.Folder)\something else"); [IO.File]::WriteAllText("$($o.Folder)\something else\Clip.txt", 'x')
$hold = [IO.File]::Open($busy, 'Open', 'Read', 'Read')
$o.ClearTemp($now, $false)
Check 'over a day old: gone' (Test-Path (Split-Path $old)) $false
Check 'newer: kept' (Test-Path $new) $true
Check 'in use: skipped' (Test-Path $busy) $true
Check "a file saved beside the copy isn't ours to delete" "$(Test-Path $own) $(Test-Path "$(Split-Path $own)\Saved by me.txt")" 'False True'
$hold.Dispose(); $o.ClearTemp([DateTime]::UtcNow, $true)
Check 'at start: all gone' "$(Test-Path $new) $(Test-Path $busy)" 'False False'
Check 'nothing else is touched' (Test-Path "$($o.Folder)\something else\Clip.txt") $true
$o2 = New-Object ClipboardPanel.Opener; $o2.Folder = "$folder\none"; Check 'nothing to clear' (Throws { $o2.ClearTemp([DateTime]::UtcNow, $true) }) 'nothing'

'== Icons and programs'
foreach ($k in '.txt', '.png', '.mp3', '.pdf', '.exe', '.zzqq', '.', 'https', 'http', 'folder', 'nonsense') { $png = $o.IconPng($k); Check "icon for $k" (PngSize $png) '24x24' }
function Same($A, $B) { [Convert]::ToBase64String($o.IconPng($A)) -eq [Convert]::ToBase64String($o.IconPng($B)) }
Check 'an unknown ending gets the plain file icon' "$(Same '.zzqq' '.') $(Same '.zzqq' 'folder')" 'True False'
Check 'links get a browser icon' (Same 'https' '.') $false
Check 'the program is named' ($o.ProgramFor('https') -ne '') $true
Check 'or not, when there is none' $o.ProgramFor('.zzqq') ''
$script:asked = 0; $o3 = New-Object ClipboardPanel.Opener; $o3.FindIcon = { param($k) $script:asked++; Colored 32 32 }
1..3 | ForEach-Object { [void]$o3.IconPng('.txt') }; Check 'each is looked up once' $script:asked 1
$o3.FindIcon = { throw 'trouble' }; Check 'trouble finding one gives none' ($null -eq $o3.IconPng('.pdf')) $true
$list = @($o.Browsers.Invoke()); "      browsers here: $(($list | ForEach-Object Name) -join ', ')"
Check 'installed browsers have a name and a program that exists' (@($list | Where-Object { -not $_.Name -or -not (Test-Path $_.Program) }).Count) 0
Check 'and never Internet Explorer' (@($list | Where-Object { $_.Program -like '*iexplore*' }).Count) 0

'== Icons and opening in the panel'
$folder = NewFolder; $p = NewPanel; [void](New-Item -ItemType Directory "$folder\open\0123456789abcdef0123456789abcdef"); $left = "$folder\open\0123456789abcdef0123456789abcdef\Clip.txt"; [IO.File]::WriteAllText($left, 'left over')
[void]$p.Start($folder); Pump { -not (Test-Path $left) }; Check 'copies left from last time are deleted at start' (Test-Path $left) $false
SendText $p 'words'; SendText $p 'http://example.com'; Send $p (Data @{ Bitmap = (Colored 30 20) })
Send $p (Data @{ FileDrop = [string[]]('C:\made up\Song.MP3') }); Send $p (Data @{ FileDrop = [string[]]('C:\made up\a.pdf') }); Send $p (Data @{ FileDrop = [string[]]('C:\made up\a.pdf', 'C:\made up\b.pdf') })
Send $p (Data @{ FileDrop = [string[]]('C:\made up\a.pdf', 'C:\made up\b.txt') }); Send $p (Data @{ FileDrop = [string[]]("$work\fake.mp3") }); Send $p (Data @{ FileDrop = [string[]]('C:\made up\README') })
$all = @((View $p).rows) + @((View $p 'media').rows) + @((View $p 'files').rows)
Check 'icon keys' (($all | ForEach-Object icon) -join ' ') 'http .txt .mp3 .png . folder folder .pdf .pdf'
Check 'hover text on the icon: files' $all[7].tip 'Show in File Explorer'
Check 'hover text on the icon: links' ($all[0].tip -like 'Open in ?*') $true
Check 'icon address' $p.Icon('.txt').Substring(0, 22) 'data:image/png;base64,'
Clear-Noted; Check 'open' $p.Open($all[1].id) '{}'; Pump { Noted }
Check 'a temporary copy beside the saved clips' ((Noted).StartsWith("run $folder\open\")) $true
$copy = (Noted).Substring(4); $p.ClockShift = [TimeSpan]::FromHours(23); $p.Tick(); Pump { -not (Test-Path $copy) } 1; Check 'kept for a day' (Test-Path $copy) $true
$p.ClockShift = [TimeSpan]::FromHours(25); $p.Tick(); Pump { -not (Test-Path $copy) }; Check 'deleted after a day' (Test-Path $copy) $false
$p.ClockShift = [TimeSpan]::Zero; $p.Opener.Run = [Action[string]] { throw 'no' }
Check 'open a clip that is gone' (IsError $p.Open('nope')) $true
[void]$p.Open($all[1].id); Pump { (View $p).notice -like 'Couldn*' }; Check 'a program that will not start: says so' (View $p).notice "Couldn't open this clip"
$p.Stop(); $p = NewPanel; [void]$p.Start($folder); Check 'icon keys after a restart' ((View $p 'files').rows[3].icon) '.pdf'; $p.Stop()
$st = New-Object ClipboardPanel.Store (NewFolder); $c = NewClip 'Old.DOCX' 'File'; $c.Icon = $null; $st.SaveList((StateOf $c)); Check 'a clip saved before icons gets one from its name' $st.Load().Clips[0].Icon '.docx'; $st.Dispose()

'== Missing files'
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder); $f = "$work\here.pdf"; [IO.File]::WriteAllText($f, 'x')
Send $p (Data @{ FileDrop = [string[]]($f) }); Send $p (Data @{ FileDrop = [string[]]($f, 'C:\none\x.pdf') }); SendText $p 'words'
function File1 { (View $p 'files').rows[1] }
[void](File1); Pump { $false } 1; Check 'a file that is there' "$((File1).gone) $((File1).detail)" "False $(Split-Path $work -Leaf)"
[Notes]::Looks = 0; 1..20 | ForEach-Object { [void](File1); $p.Tick() }; Pump { $false } 1; Check 'not looked at again right away' ([Notes]::Looks) 0
[IO.File]::Delete($f); $p.ClockShift = [TimeSpan]::FromSeconds(31); Pump { (File1).gone }
Check 'moved or deleted' "$((File1).gone) $((File1).detail)" "True Can't find this file"
Check 'several, all missing' (View $p 'files').rows[0].detail "Can't find these files"
Check 'text is never missing' (View $p).rows[0].gone $false
Clear-Noted; [void]$p.Open((File1).id); Pump { (View $p).notice }
Check 'opening it says so and runs nothing' "$((View $p).notice)$(Noted)" "Can't find this file"
$script:dragged = $null; $script:at = At 100 100; $script:down = $true; [void]$p.Press((File1).id, 'row'); $script:at = At 100 200; Pump { $script:dragged } 1; $script:down = $false
Check 'it cannot be dragged' ($null -eq $script:dragged) $true
[IO.File]::WriteAllText($f, 'x'); $p.ClockShift = [TimeSpan]::FromSeconds(62); Pump { -not (File1).gone }; Check 'back again' (File1).gone $false
[Notes]::SlowMs = 5000; $p.ClockShift = [TimeSpan]::FromSeconds(100); [void](View $p 'files'); Pump { $false } 1
$t = [Diagnostics.Stopwatch]::StartNew(); [void]$p.View('files', 0, 60); $took = $t.ElapsedMilliseconds
Check "a slow drive: the list still comes in $took ms, under 50" ($took -lt 50) $true
SendText $p 'more'; Check 'and copies are still recorded' (Titles2 $p) 'more,words'
$t.Restart(); $p.Stop(); Check 'and stopping is not held up' ($t.ElapsedMilliseconds -lt 1500) $true
[Notes]::SlowMs = 0
