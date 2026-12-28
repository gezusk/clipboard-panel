$ix = New-Object ClipboardPanel.Index
function When([string]$Local) { [DateTime]::SpecifyKind([DateTime]$Local, 'Local').ToUniversalTime() }
function Q([hashtable]$F) { $q = New-Object ClipboardPanel.Query; foreach ($k in $F.Keys) { foreach ($v in @($F[$k])) { $q.Set($k, $v, $true) } }; $q }
'== Filters: dates'
function On([string]$Copied, $Query, [string]$Now = '2026-12-26 15:00') { $c = NewClip 'x'; $c.LastCopied = When $Copied; $ix.Put($c, (NewPayload 'x')); $Query.Matches($c, $ix, [DateTime]$Now) }
$q = Q @{ date = 'Today' }
Check 'today' "$(On '2026-12-26 00:01' $q) $(On '2026-12-25 23:59' $q) $(On '2026-12-26 14:59' $q)" 'True False True'
Check 'after midnight, today is the new day' "$(On '2026-12-26 23:59' $q '2026-12-27 00:00') $(On '2026-12-27 00:00' $q '2026-12-27 00:01')" 'False True'
$q = Q @{ date = 'Yesterday' }; Check 'yesterday' "$(On '2026-12-25 00:00' $q) $(On '2026-12-25 23:59' $q) $(On '2026-12-26 00:00' $q) $(On '2026-12-24 23:59' $q)" 'True True False False'
$q = Q @{ date = 'Last 7 days' }; Check 'last 7 days, counting today' "$(On '2026-12-20 00:00' $q) $(On '2026-12-19 23:59' $q) $(On '2026-12-26 10:00' $q)" 'True False True'
$q = Q @{ date = 'Last 30 days' }; Check 'last 30 days' "$(On '2026-11-27 00:00' $q) $(On '2026-11-26 23:59' $q)" 'True False'
$q = Q @{ date = '2026-12-14 2026-12-14' }; Check 'one day' "$(On '2026-12-14 00:00' $q) $(On '2026-12-14 23:59' $q) $(On '2026-12-15 00:00' $q) $(On '2026-12-13 23:59' $q)" 'True True False False'
foreach ($v in '2026-12-14 2026-12-18', '2026-12-18 2026-12-14') { $q = Q @{ date = $v }; Check "several days: $v" "$(On '2026-12-13 23:59' $q) $(On '2026-12-14 00:00' $q) $(On '2026-12-18 23:59' $q) $(On '2026-12-19 00:00' $q)" 'False True True False' }
$q = Q @{ date = '2026-10-31 2026-11-01' }; Check 'when the clocks go back' "$(On '2026-10-30 23:59' $q) $(On '2026-10-31 00:00' $q) $(On '2026-11-01 23:59' $q) $(On '2026-11-02 00:00' $q)" 'False True True False'
$q = Q @{ date = '2026-03-08 2026-03-08' }; Check 'when they go forward' "$(On '2026-03-08 00:00' $q) $(On '2026-03-08 23:59' $q) $(On '2026-03-09 00:00' $q)" 'True True False'
foreach ($bad in 'Tomorrow', '2026-13-40 2026-12-01', '2026-12-01', '') { Check "not a date: '$bad'" (Throws { Q @{ date = $bad } }) 'ArgumentException' }

'== Filters: types'
$types = 'Plain text,Formatted text,Links,Pictures,Audio,Video,Documents,Spreadsheets,PDFs,Scripts,Folders,Other files' -split ','
function Kinds($Clip, $Payload) { $ix.Put($Clip, $Payload); ($types | Where-Object { (Q @{ type = $_ }).Matches($Clip, $ix, [DateTime]::Now) }) -join ',' }
function FileKinds([string]$Look, [string[]]$Paths) { $f = New-Object ClipboardPanel.Payload; $f.Formats['files'] = [Text.Encoding]::Unicode.GetBytes($Paths -join "`n"); Kinds (NewClip 'f' $Look) $f }
Check 'plain text' (Kinds (NewClip 'x') (NewPayload 'x')) 'Plain text'
$rich = NewPayload 'x'; $rich.Formats['html'] = [byte[]](1, 2); Check 'formatted text' (Kinds (NewClip 'x') $rich) 'Formatted text'
Check 'links' (Kinds (NewClip 'https://a.example' 'Link') (NewPayload 'https://a.example')) 'Links'
Check 'copied picture' (Kinds (NewClip 'Picture' 'Image') $null) 'Pictures'
foreach ($t in @('Picture', 'a.JPG', 'Pictures'), @('Audio', 'a.mp3', 'Audio'), @('Video', 'a.mp4', 'Video'), @('File', 'a.docx', 'Documents'), @('File', 'a.PPTX', 'Documents'), @('File', 'a.txt', 'Documents'),
    @('File', 'a.xlsx', 'Spreadsheets'), @('File', 'a.csv', 'Spreadsheets'), @('File', 'a.pdf', 'PDFs'), @('Folder', 'Budget 1.2', 'Folders'), @('File', 'a.ps1', 'Scripts'), @('File', 'a.BAT', 'Scripts'), @('File', 'a.cmd', 'Scripts'), @('File', 'a.zip', 'Other files'), @('File', 'noending', 'Other files')) { Check "$($t[1])" (FileKinds $t[0] "C:\made up\$($t[1])") $t[2] }
Check 'several files: any of them' (FileKinds 'Mixed' @('C:\made up\a.pdf', 'C:\made up\b.xlsx', 'C:\made up\Reports')) 'Spreadsheets,PDFs,Folders'
Check 'not a type' (Throws { Q @{ type = 'Socks' } }) 'ArgumentException'

'== Filters: programs'
$c = NewClip 'x'; foreach ($t in @('chrome', 'Chrome'), @('WINWORD', 'Word'), @('explorer', 'File Explorer'), @('notepad++', 'Notepad++'), @('OddTool', 'OddTool'), @('', 'Unknown')) { Check "from '$($t[0])'" ([ClipboardPanel.Query]::ProgramName($t[0])) $t[1] }
$c.Source = 'CHROME'; $ix.Put($c, (NewPayload 'x')); Check 'only from that program' "$((Q @{ from = 'Chrome' }).Matches($c, $ix, [DateTime]::Now)) $((Q @{ from = 'Word' }).Matches($c, $ix, [DateTime]::Now))" 'True False'

'== Filters: together, and what they are called'
$c = NewClip 'report'; $c.LastCopied = When '2026-12-26 09:00'; $c.Source = 'chrome'; $ix.Put($c, (NewPayload 'report'))
$now = [DateTime]'2026-12-26 15:00'
Check 'two types widen' (Q @{ type = 'Links', 'Plain text' }).Matches($c, $ix, $now) $true
Check 'different kinds narrow' "$((Q @{ type = 'Plain text'; date = 'Today' }).Matches($c, $ix, $now)) $((Q @{ type = 'Plain text'; date = 'Yesterday' }).Matches($c, $ix, $now)) $((Q @{ type = 'Links'; date = 'Today' }).Matches($c, $ix, $now))" 'True False False'
$q = Q @{ type = 'Plain text' }; $q.Words = 'nothing'; Check 'with words too' $q.Matches($c, $ix, $now) $false
function Labels($Query) { ($Query.Labels($now) | ForEach-Object { "$($_.Key):$($_.Value)" }) -join ' | ' }
Check 'labels' (Labels (Q @{ type = 'PDFs', 'Links'; date = '2026-12-18 2026-12-14'; from = 'Chrome' })) 'date:Dec 14 to Dec 18 | type:Links, PDFs | from:Chrome'
Check 'one day, last year' (Labels (Q @{ date = '2025-12-14 2025-12-14' })) 'date:Dec 14, 2025'
Check 'many types' (Labels (Q @{ type = 'Links', 'PDFs', 'Audio', 'Video', 'Folders' })) 'type:Links, Audio and 3 more'
$q = Q @{ type = 'Links', 'PDFs'; date = 'Today' }; $q.Set('type', 'Links', $false); Check 'one type off' (Labels $q) 'date:Today | type:PDFs'
$q.Set('type', '', $false); Check 'all types off' (Labels $q) 'date:Today'; $q.Set('date', '', $false); Check 'none left' "$($q.Any) $($q.Filtering)" 'False False'

'== Filters on the panel'
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder)
function Offered { ($p.FilterChoices() | ConvertFrom-Json).offered -join ',' }
Check 'no clips, no types' (Offered) ''
SendText $p 'plain one'; Send $p (Data @{ UnicodeText = 'rich'; 'HTML Format' = 'Version:0.9 <b>rich</b>' }); SendText $p 'https://a.example/x'
Send $p (Data @{ FileDrop = [string[]]('C:\made up\a.pdf') }); [void]$p.Pin((View $p 'files').rows[0].id, $true)
Check 'only types that saved clips have, pinned ones too' (Offered) 'Plain text,Formatted text,Links,PDFs'
Send $p (Data @{ FileDrop = [string[]]('C:\made up\a.ps1') }); Check 'a new type shows' (Offered) 'Plain text,Formatted text,Links,PDFs,Scripts'
$s = (View $p 'files').rows[0].id; [void]$p.StartFilters(); [void]$p.Choose('type', 'Scripts', $true); [void]$p.Delete($s); Check 'one that is picked stays without clips' (Offered) 'Plain text,Formatted text,Links,PDFs,Scripts'
[void]$p.ApplyFilters(); [void]$p.Choose('type', 'Scripts', $false); Check 'and while it still filters the list' (Offered) 'Plain text,Formatted text,Links,PDFs,Scripts'
[void]$p.ApplyFilters(); Check 'then it goes away' (Offered) 'Plain text,Formatted text,Links,PDFs'
Check 'filter' $p.Filter('type', 'Links', $true) '{}'; [void]$p.Filter('type', 'PDFs', $true)
$v = View $p; Check 'every tab, with counts' "$(Titles2 $p) $($v.tabs.text.count) $($v.tabs.files.count) $($v.tabs.pinned.count) $($v.searching)" 'https://a.example/x 1 0 1 True'
Check 'its label' "$($v.labels.kind) $($v.labels.text)" 'type Links, PDFs'
[void]$p.Search('nothing'); Check 'with words' (View $p).total 0; [void]$p.Search('')
$was = (View $p).arrivals; $script:incoming = (Data @{ UnicodeText = 'hidden' }); $p.Recorder.Changed(); Pump { (View $p).notice }
Check 'a new clip the filter hides is kept, and says so' "$((View $p).notice) $((View $p).arrivals - $was)" 'New clip kept, but hidden by a filter 0'
SendText $p 'https://a.example/y'; Check 'one that matches arrives as usual' "$((View $p).arrivals - $was) $(Titles2 $p)" '1 https://a.example/y,https://a.example/x'
[void]$p.StartFilters(); $c = $p.FilterChoices() | ConvertFrom-Json; Check 'what is on' "$($c.types -join ',') '$($c.date)' '$($c.from)' $($c.today)" "Links,PDFs '' '' $([DateTime]::Now.ToString('yyyy-MM-dd'))"
$was = View $p; [void]$p.Choose('type', 'PDFs', $false); [void]$p.Choose('date', 'Yesterday', $true); $c = $p.FilterChoices() | ConvertFrom-Json
Check 'choices wait for Apply' "$($c.types -join ',') $($c.date) / $((View $p).labels.text -join '|') $((View $p).total -eq $was.total)" 'Links Yesterday / Links, PDFs True'
[void]$p.StartFilters(); $c = $p.FilterChoices() | ConvertFrom-Json; Check 'opened again without Apply, they are forgotten' "$($c.types -join ',') '$($c.date)'" "Links,PDFs ''"
[void]$p.Choose('type', 'PDFs', $false); Check 'Apply' "$($p.ApplyFilters()) $((View $p).labels.text -join '|')" '{} Links'
[void]$p.Choose('type', 'Folders', $true); Check 'later choices wait again' ((View $p).labels.text -join '|') 'Links'
Check 'an unknown choice' "$(IsError $p.Choose('size', 'big', $true)) $(IsError $p.Choose('type', 'Socks', $true))" 'True True'
[void]$p.ClearChoices(); Check 'clear all waits too' ((View $p).labels.text -join '|') 'Links'
Check 'clear all' "$($p.ApplyFilters()) $((View $p).searching) $((View $p).total) $((View $p).labels.Count)" '{} False 5 0'
[void]$p.Filter('date', '2026-12-18 2026-12-14', $true); [void]$p.StartFilters(); $c = $p.FilterChoices() | ConvertFrom-Json; Check 'picked days, earliest first' "$($c.date) $($c.first) $($c.last)" 'Dec 14 to Dec 18 2026-12-14 2026-12-18'
[void]$p.Filter('date', 'Today', $true); Check 'one date at a time' "$((View $p).labels.text) $((View $p).total)" 'Today 5'
$p.ClockShift = [TimeSpan]::FromHours(24); $p.Tick(); Check 'tomorrow, nothing is from today' (View $p).total 0; $p.ClockShift = [TimeSpan]::Zero
Check 'an unknown filter' "$(IsError $p.Filter('size', 'big', $true)) $(IsError $p.Filter('type', 'Socks', $true)) $((View $p).labels.text)" 'True True Today'
[void]$p.StartFilters(); [void]$p.ClearChoices(); [void]$p.ApplyFilters(); $script:choose = 'Unknown'; $script:offered = $null; [void]$p.PickProgram(); Pump { $script:offered }
Check 'a program waits for Apply' "$(($p.FilterChoices() | ConvertFrom-Json).from) $((View $p).labels.Count)" 'Unknown 0'; [void]$p.ApplyFilters()
Check 'programs with saved clips' "$($script:offered) $((View $p).labels.text)" 'Any program,Unknown Unknown'
$script:copiedFrom = 'chrome'; SendText $p 'from the web'; $script:copiedFrom = ''; $script:choose = 'Chrome'; $script:offered = $null; [void]$p.PickProgram(); Pump { $script:offered }; [void]$p.ApplyFilters()
Check 'each program by its own name' "$($script:offered) $(Titles2 $p)" 'Any program,Chrome,Unknown from the web'; [void]$p.Filter('from', '', $false); [void]$p.Delete(((View $p).rows | Where-Object title -eq 'from the web').id); [void]$p.StartFilters()
$script:choose = 'Any program'; $script:offered = $null; [void]$p.PickProgram(); Pump { $script:offered }; [void]$p.ApplyFilters(); Check 'any program' (View $p).labels.Count 0
[void]$p.Filter('type', 'Links', $true); $p.Stop(); $p = NewPanel; [void]$p.Start($folder); Check 'off after a restart' "$((View $p).searching) $((View $p).total)" 'False 5'
[void]$p.Filter('type', 'Formatted text', $true); Pump { -not (View $p).reading }; Check 'types of saved clips are known again' "$(Titles2 $p) $(Offered)" 'rich Plain text,Formatted text,Links,PDFs'; $p.Stop()
