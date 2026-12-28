'== Which clip Ctrl+V would paste'
function Ready($P) { (@(foreach ($t in 'text', 'media', 'files', 'pinned') { (View $P $t).rows | Where-Object ready | ForEach-Object title }) -join ',') }
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder)
Check 'none before the first copy' (Ready $p) ''
SendText $p 'one'; Check 'the clip just copied' (Ready $p) 'one'
SendText $p 'two'; Check 'then the next one' (Ready $p) 'two'
Send $p (Data @{ FileDrop = [string[]]('C:\none\a.pdf') }); Check 'in any tab, and only one' (Ready $p) 'a.pdf'
$one = ((View $p).rows | Where-Object title -eq 'one').id
$was = $p.Version(); [void]$p.Copy($one); Check 'a clip clicked in the panel' "$(Ready $p) $($p.Version() -ne $was)" 'one True'
$script:incoming = $script:written; $p.Recorder.Changed(); Pump { $false } 1; Check 'and Windows reporting that copy changes nothing' (Ready $p) 'one'
SendText $p 'two'; [void]$p.CopyPlain($one); Check 'copied as plain text' (Ready $p) 'one'
[void]$p.Pin($one, $true); Check 'still, once it is pinned' (Ready $p) 'one'
[void]$p.Drop('dropped in', ''); Pump { (Titles2 $p) -like 'dropped in*' }; Check 'dropping something in does not touch the clipboard' (Ready $p) 'one'
SendText $p 'Tr0ub4dor&3'; Check 'a password-like clip' (Ready $p) ([string][char]0x2022 * 12)
function Unkept($Data, [string]$What) { SendText $p 'two'; $script:incoming = $Data; $p.Recorder.Changed(); Pump { -not (Ready $p) } 3; Check "none after $What" (Ready $p) '' }
Unkept (Data @{ UnicodeText = 'x'; 'Clipboard Viewer Ignore' = 'x' }) 'something marked private'
Unkept (Data @{ UnicodeText = 'a' * (25MB + 1) }) 'something too large to keep'
Unkept 'busy' 'a copy that could not be read'
Unkept (Data @{}) 'the clipboard is emptied'
SendText $p 'two'; [void]$p.Pause($true); $script:incoming = (Data @{ UnicodeText = 'while paused' }); $p.Recorder.Changed(); Pump { -not (Ready $p) } 3; Check 'none after a copy made while paused' (Ready $p) ''; [void]$p.Pause($false)
SendText $p 'two'; $script:incoming = 'busy'; [void]$p.Copy($one); Check 'a click that could not copy leaves it alone' (Ready $p) 'two'
$p.Stop()
