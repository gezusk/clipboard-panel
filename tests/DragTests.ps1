'== Dragging a clip out'
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder); $work = NewFolder; [void](New-Item -ItemType Directory $work); 1..3 | ForEach-Object { [IO.File]::WriteAllText("$work\$_.pdf", 'x') }
function Drag([string]$Id) { $script:dragged = $null; $script:down = $true; $script:at = At 100 100; [void]$p.Press($Id, 'row'); $script:at = At 120 100; Pump { $script:dragged } 2; $script:down = $false; Pump { $false } 0 }
function Offers { ($script:dragged.GetFormats($false) | Sort-Object) -join ',' }
function Copies { @(Get-ChildItem "$folder\open" -Recurse -File -ErrorAction SilentlyContinue).Count }
Send $p (Data @{ UnicodeText = 'styled'; 'Rich Text Format' = (Raw (Ascii '{\rtf1 one}')); 'HTML Format' = (Raw (Ascii '<b>one</b>')) })
Drag (View $p).rows[0].id; Check 'text offers every form it was copied in' (Offers) 'ClipboardPanel.Id,HTML Format,Rich Text Format,UnicodeText'
Send $p (Data @{ FileDrop = [string[]]("$work\1.pdf", "$work\2.pdf") }); Drag (View $p 'files').rows[0].id
Check 'files offer their locations' ($script:dragged.GetData('FileDrop', $false) -join '|') "$work\1.pdf|$work\2.pdf"
Check 'and no copy is made' (Copies) 0
Send $p (Data @{ Bitmap = (Colored 60 40) }); Drag (View $p 'media').rows[0].id; $f = $script:dragged.GetData('FileDrop', $false)
Check 'a picture offers itself and a file' "$($script:dragged.GetDataPresent('Bitmap', $false)) $($f.Count) $($f[0] -like "$folder\open\*\Clip.png") $(PngSize ([IO.File]::ReadAllBytes($f[0])))" 'True 1 True 60x40'
SendText $p 'Tr0ub4dor&3'; $n = Copies; Drag (View $p).rows[0].id
Check 'password-like: the text, marked private' "$($script:dragged.GetData('UnicodeText', $false)) $([ClipboardPanel.Rules]::IsPrivate($script:dragged))" 'Tr0ub4dor&3 True'
Check 'and no file is made' (Copies) $n

'== Dropping things in'
function Arrived { $v = View $p; "$($v.arrivals - $script:n0) $($v.arrivedIn) $((View $p $v.arrivedIn).rows[0].title)" }
function DropIn([string]$Text, [string]$Files) { $script:n0 = (View $p).arrivals; [void]$p.Drop($Text, $Files); Pump { (View $p).arrivals -ne $script:n0 } 2 }
DropIn 'dropped words' ''; Check 'text' (Arrived) '1 text dropped words'
DropIn 'https://example.com/x' ''; Check 'a link' "$(Arrived) $((View $p).rows[0].look)" '1 text https://example.com/x Link'
DropIn '' "$work\1.pdf"; Check 'one file' (Arrived) '1 files 1.pdf'
DropIn 'ignored' "$work\1.pdf`n$work\2.pdf`n$work\3.pdf"; Check 'three files' (Arrived) '1 files 3 files'
DropIn '' 'C:\made up\song.mp3'; Check 'a song goes to Media' (Arrived) '1 media song.mp3'
[void]$p.Pause($true); DropIn 'while paused' ''; Check 'works while paused' "$(Arrived) $((View $p).paused)" '1 text while paused True'
[void]$p.Pause($false)
DropIn 'An0ther&pass' ''; $r = (View $p).rows[0]; Check 'password-like text is hidden, and not saved' "$($r.secret) $($r.secondsLeft -gt 50) $(Test-Path "$folder\clips\$($r.id).dat")" 'True True False'
foreach ($bad in @('', ''), @('', "::{645FF040-5081-101B-9F08-00AA002F954E}`nsong.mp3")) {
    $p.ClockShift = $p.ClockShift.Add([TimeSpan]::FromSeconds(11)); $p.Tick(); $before = (View $p).arrivals; [void]$p.Drop($bad[0], $bad[1])
    Check "not something to keep: '$($bad[1])'" "$((View $p).notice) $((View $p).arrivals - $before)" 'Only text, links and files can be dropped here 0'
}
[void]$p.Drop(('a' * (25MB + 1)), ''); Check 'too large' (View $p).notice 'Too large to keep'

'== Dropped back onto the panel'
DropIn 'mine' ''; $before = Titles2 $p; $n = (View $p).arrivals
$script:duringDrag = { $script:answered = $p.Drop('mine', '') }; Drag (View $p).rows[1].id; $script:duringDrag = $null; Pump { $false } 1
Check 'nothing changes' "$($script:answered) $((View $p).arrivals - $n) $((Titles2 $p) -eq $before)" '{} 0 True'
$p.DoDrag = { throw 'trouble' }; Drag (View $p).rows[1].id; DropIn 'afterward' ''; Check 'and later drops still work' (Arrived) '1 text afterward'
$p.Stop(); Check 'after stopping' (IsError $p.Drop('x', '')) $true
