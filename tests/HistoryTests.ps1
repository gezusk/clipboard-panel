'== The list'
$usual = New-Object ClipboardPanel.Settings
$t0 = (Utc 2026 12 26 12 0 0)
function NewHistory { New-Object ClipboardPanel.History (New-Object ClipboardPanel.State) }
function Titles($H, [string]$Tab) { ($H.In($Tab) | ForEach-Object Title) -join ',' }
function NewSecret([string]$Title, [DateTime]$Now) { $c = NewClip $Title; $c.SecretUntil = $Now.AddSeconds(60); $c }

$h = NewHistory
$one = $h.Add((NewClip 'one'), $t0); $two = $h.Add((NewClip 'two'), $t0.AddMinutes(1)); $pic = $h.Add((NewClip 'pic' 'Image'), $t0.AddMinutes(2))
[void]$h.Add((NewClip 'doc' 'File'), $t0)
Check 'newest first' (Titles $h 'text') 'two,one'
Check 'media' (Titles $h 'media') 'pic'
Check 'files' (Titles $h 'files') 'doc'
$v = $h.Version
$again = $h.Add((NewClip 'one'), $t0.AddMinutes(3))
Check 'duplicate returns the first clip' $again.Id $one.Id
Check 'duplicate moves to the top' (Titles $h 'text') 'one,two'
Check 'version rises' ($h.Version -gt $v) $true
$h.Touch($two.Id, $t0.AddMinutes(4)); Check 'touch moves to the top' (Titles $h 'text') 'two,one'
$same = NewHistory; foreach ($n in 'a', 'b', 'c') { [void]$same.Add((NewClip $n), $t0) }
Check 'same moment: last added first' (Titles $same 'text') 'c,b,a'

$h.Pin($one.Id, $true, $t0.AddMinutes(5))
Check 'pinned leaves its tab' (Titles $h 'text') 'two'
Check 'pinned appears in Pinned' (Titles $h 'pinned') 'one'
[void]$h.Add((NewClip 'one'), $t0.AddMinutes(6))
Check 'copied again stays pinned' (Titles $h 'pinned') 'one'
Check 'and adds no row' (Titles $h 'text') 'two'
$h.Touch($one.Id, $t0.AddMinutes(3)); $h.Pin($one.Id, $false, $t0.AddMinutes(7))
Check 'unpinned goes back by its last copy' (Titles $h 'text') 'two,one'
Check 'remove' ($h.Remove($one.Id) -join ',') $one.Id
Check 'removed' (Titles $h 'text') 'two'
Check 'remove unknown' @($h.Remove('nope')).Count 0
Check 'unknown tab' (Throws { $h.In('nope') }) 'ArgumentException'

'== Limits'
$h = NewHistory
$old = $h.Add((NewClip 'oldest'), $t0); $keep = $h.Add((NewClip 'pinned'), $t0); $h.Pin($keep.Id, $true, $t0)
1..499 | ForEach-Object { [void]$h.Add((NewClip "n$_"), $t0.AddSeconds($_)) }
Check '500 clips all stay' @($h.Tidy($t0.AddHours(1), $usual, $true)).Count 0
[void]$h.Add((NewClip 'one more'), $t0.AddSeconds(600))
Check 'the 501st removes the oldest' ($h.Tidy($t0.AddHours(1), $usual, $true) -join ',') $old.Id
Check '500 left' $h.In('text').Count 500
Check 'pinned is extra' (Titles $h 'pinned') 'pinned'

$h = NewHistory
$txt = $h.Add((NewClip 'old text'), $t0)
$ids = foreach ($i in 1..5) { $c = NewClip "img$i" 'Image'; $c.ImageBytes = 50MB; $h.Add($c, $t0.AddMinutes($i)).Id }
$h.Pin($ids[0], $true, $t0)
Check 'exactly 200 MB of images stays' @($h.Tidy($t0.AddHours(1), $usual, $true)).Count 0
$c = NewClip 'img6' 'Image'; $c.ImageBytes = 1; [void]$h.Add($c, $t0.AddMinutes(6))
Check 'over 200 MB removes the oldest image' ($h.Tidy($t0.AddHours(1), $usual, $true) -join ',') $ids[1]
Check 'and no text' (Titles $h 'text') 'old text'
Check 'and no pinned image' (Titles $h 'pinned') 'img1'

$h = NewHistory; $now = $t0.AddDays(40)
$gone = $h.Add((NewClip 'gone'), $now.AddDays(-30).AddMinutes(-1)); [void]$h.Add((NewClip 'stays'), $now.AddDays(-29))
$p = $h.Add((NewClip 'pinned'), $t0); $h.Pin($p.Id, $true, $t0)
Check 'cleared after 30 days' ($h.Tidy($now, $usual, $true) -join ',') $gone.Id
Check '29 days stays' (Titles $h 'text') 'stays'
Check 'pinned stays' (Titles $h 'pinned') 'pinned'

'== Passwords in the list'
$h = NewHistory; $s = $h.Add((NewSecret 'pw' $t0), $t0); [void]$h.Add((NewClip 'plain'), $t0)
Check 'never in what is saved' (($h.Snapshot($false).Clips | ForEach-Object Title) -join ',') 'plain'
Check 'still there at 59 seconds' @($h.Tidy($t0.AddSeconds(59), $usual, $true)).Count 0
Check 'gone at 60 seconds' ($h.Tidy($t0.AddSeconds(60), $usual, $true) -join ',') $s.Id
$s = $h.Add((NewSecret 'pw' $t0), $t0); [void]$h.Add((NewSecret 'pw' $t0.AddSeconds(30)), $t0.AddSeconds(30))
Check 'copying it again restarts the minute' @($h.Tidy($t0.AddSeconds(80), $usual, $true)).Count 0
$h.Keep($s.Id)
Check 'kept' @($h.Tidy($t0.AddSeconds(200), $usual, $true)).Count 0
Check 'kept is saved' $h.Snapshot($false).Clips.Count 2
[void]$h.Add((NewSecret 'pw' $t0.AddSeconds(300)), $t0.AddSeconds(300))
Check 'a kept one stays kept when copied again' @($h.Tidy($t0.AddSeconds(900), $usual, $true)).Count 0
$s = $h.Add((NewSecret 'pw2' $t0), $t0); $h.Pin($s.Id, $true, $t0)
Check 'pinning keeps' ($null -eq $h.Find($s.Id).SecretUntil) $true
$snap = $h.Snapshot($true); $snap.Clips[0].Title = 'changed'
Check 'what is saved is a copy' ($h.Snapshot($true).Clips[0].Title -ne 'changed') $true
Check 'paused is saved' $snap.Paused $true

'== Limits that can change'
function Limit([int]$Days = 30, [int]$Clips = 500, [int]$Mb = 200) { [ClipboardPanel.Settings]::Read("{""clearDays"":$Days,""mostClips"":$Clips,""imageMb"":$Mb}") }
$now = $t0.AddDays(400)
function Aged { $x = NewHistory; foreach ($d in 390, 31, 29, 8, 6, 0) { [void]$x.Add((NewClip "d$d"), $now.AddDays(-$d)) }; $k = $x.Add((NewClip 'pin'), $t0); $x.Pin($k.Id, $true, $t0); $x }
$h = Aged; [void]$h.Tidy($now, (Limit 30), $true); Check '30 days' (Titles $h 'text') 'd0,d6,d8,d29'
$h = Aged; [void]$h.Tidy($now, (Limit 7), $true); Check '7 days' (Titles $h 'text') 'd0,d6'
$h = Aged; Check 'Never' @($h.Tidy($now, (Limit 0), $true)).Count 0
[void]$h.Add((NewClip 'd31'), $now); [void]$h.Tidy($now, (Limit 30), $true); Check 'copied again, so it stays' (Titles $h 'text') 'd31,d0,d6,d8,d29'
Check 'pinned stays in every case' (Titles $h 'pinned') 'pin'
$h = NewHistory; 1..40 | ForEach-Object { [void]$h.Add((NewClip "n$_"), $t0.AddDays($_)) }
[void]$h.Tidy($now, (Limit 0 10), $true); Check 'Never still keeps to the number' (Titles $h 'text') 'n40,n39,n38,n37,n36,n35,n34,n33,n32,n31'
function Images { $x = NewHistory; [void]$x.Add((NewClip 'words'), $t0); foreach ($i in 1..4) { $c = NewClip "img$i" 'Image'; $c.ImageBytes = 10MB; [void]$x.Add($c, $t0.AddMinutes($i)) }; $x }
$h = Images; [void]$h.Tidy($now, (Limit 0 500 20), $true); Check 'a lower image limit' "$(Titles $h 'media') $(Titles $h 'text')" 'img4,img3 words'
$h = Aged; $s = $h.Add((NewSecret 'pw' $now), $now)
Check 'settings that could not be read clear nothing but passwords' ($h.Tidy($now.AddSeconds(61), (Limit 1 10 10), $false) -join ',') $s.Id
$rnd = New-Object Random 7; $same = 0; $some = 0
foreach ($n in 1..20) {
    $h = NewHistory
    foreach ($i in 1..60) { $c = NewClip "m$i" $(if ($rnd.Next(3)) { 'Text' } else { 'Image' }); if ("$($c.Look)" -eq 'Image') { $c.ImageBytes = $rnd.Next(1, 9) * 1MB }; $c = $h.Add($c, $now.AddHours(-$rnd.Next(1500))); if (-not $rnd.Next(8)) { $h.Pin($c.Id, $true, $now) } }
    [void]$h.Add((NewSecret 'pw' $now.AddSeconds(-90)), $now.AddSeconds(-90)); $want = Limit $rnd.Next(0, 60) $rnd.Next(10, 60) $rnd.Next(10, 60)
    $v = $h.Version; $says = $h.WouldClear($now, $want); if ($h.Version -ne $v) { $says = 'changed something' }
    $did = @($h.Tidy($now, $want, $true)).Count - 1; if ($did -eq $says) { $same++ }; if ($did) { $some++ }
}
Check 'the number it warns about is the number that goes' "$same $($some -gt 15)" '20 True'
