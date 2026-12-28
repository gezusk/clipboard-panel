'== Encrypted saving'
$folder = NewFolder
$store = New-Object ClipboardPanel.Store $folder
Check 'starts empty' $store.Load().Clips.Count 0
Check 'an empty start is not trouble' $store.Load().SetAside $false

$a = NewClip 'zebra-title'; $a.Detail = 'zebra-detail'; $a.Source = 'zebra-program'; $a.HasThumb = $true; $a.ImageBytes = 7
$a.LastCopied = (Utc 2026 12 1 9 8 7); $a.PinnedAt = (Utc 2026 12 2 0 0 0)
$b = NewClip 'zebra-second'; $b.LastCopied = (Utc 2026 12 3 0 0 0)
$store.SaveClip($a.Id, (NewPayload 'zebra-text'), [byte[]](1, 2, 3))
$store.SaveClip($b.Id, (NewPayload 'zebra-other'), $null)
$s = StateOf $a, $b; $s.Paused = $true
$store.SaveList($s)
$l = $store.Load()
Check 'clips come back' $l.Clips.Count 2
Check 'paused comes back' $l.Paused $true
foreach ($f in 'Id', 'Tab', 'Look', 'Title', 'Detail', 'Source', 'Hash', 'Bytes', 'ImageBytes', 'HasThumb') { Check "$f comes back" $l.Clips[0].$f $a.$f }
Check 'time comes back' $l.Clips[0].LastCopied.ToString('o') $a.LastCopied.ToString('o')
Check 'pin comes back' $l.Clips[0].PinnedAt.ToString('o') $a.PinnedAt.ToString('o')
Check 'not pinned comes back' ($null -eq $l.Clips[1].PinnedAt) $true
Check 'contents come back' (TextOf $store.LoadClip($a.Id)) 'zebra-text'
Check 'thumbnail comes back' ($store.LoadThumb($a.Id) -join ',') '1,2,3'
Check 'no thumbnail' ($null -eq $store.LoadThumb($b.Id)) $true
$store.SaveClip($b.Id, (NewPayload 'zebra-new'), $null)
Check 'saving again replaces' (TextOf $store.LoadClip($b.Id)) 'zebra-new'

function FindsText([string]$In, [string]$What) {
    foreach ($f in Get-ChildItem $In -Recurse -File -Force) {
        if ($f.Name -match $What) { return "name: $($f.Name)" }
        if ($f.Name -eq 'panel.lock') { continue }
        $raw = [IO.File]::ReadAllBytes($f.FullName)
        if ([Text.Encoding]::GetEncoding(28591).GetString($raw).Replace("`0", '') -match $What) { return $f.Name }
    }
    'nothing'
}
$plain = NewFolder; [void](New-Item -ItemType Directory $plain)
[IO.File]::WriteAllBytes("$plain\x", [Text.Encoding]::Unicode.GetBytes('a zebra-text b'))
Check 'the search below can find text' (FindsText $plain 'zebra') 'x'
Check 'nothing readable on disk' (FindsText $folder 'zebra') 'nothing'
Check 'file dates say nothing' ((Get-ChildItem "$folder\clips" -File | ForEach-Object { $_.LastWriteTimeUtc.Year; $_.CreationTimeUtc.Year } | Sort-Object -Unique) -join ',') '2000'

Check 'second panel is refused' (Throws { New-Object ClipboardPanel.Store $folder }) 'AlreadyOpenException'
$store.Dispose()
$store = New-Object ClipboardPanel.Store $folder
Check 'opens after the first closes' $store.Load().Clips.Count 2

foreach ($bad in '..\list', 'x', '', $null, ('A' * 32)) { Check "bad id refused: '$bad'" (Throws { $store.LoadClip($bad) }) 'InvalidDataException' }
$store.Delete('..\list'); Check 'bad id deletes nothing' (Test-Path "$folder\list.dat") $true

'== Saving, when something goes wrong'
[IO.File]::WriteAllBytes("$folder\clips\$($a.Id).dat", [byte[]](1..50))
Check 'damaged clip' (Throws { $store.LoadClip($a.Id) }) 'InvalidDataException'
Check 'the others still load' (TextOf $store.LoadClip($b.Id)) 'zebra-new'
Check 'missing clip' (Throws { $store.LoadClip([ClipboardPanel.Clip]::NewId()) }) 'InvalidDataException'

function Halve([string]$Path) { $x = [IO.File]::ReadAllBytes($Path); [IO.File]::WriteAllBytes($Path, [byte[]]$x[0..([int]($x.Length / 2))]) }
$store.SaveList((StateOf $a)); $store.SaveList((StateOf $a, $b))
Halve "$folder\list.dat"
$l = $store.Load()
Check 'half a list: the backup is used' $l.Clips.Count 1
Check 'the pin survives' ($null -ne $l.Clips[0].PinnedAt) $true
$store.SaveList((StateOf $a, $b))
Check 'saves normally afterward' $store.Load().Clips.Count 2
Check 'the good backup was not replaced by the damaged list' (Test-Path "$folder\list.bak") $true
Halve "$folder\list.dat"
Check 'and the backup still works' ($store.Load().Clips.Count -gt 0) $true

$store.SaveList((StateOf $a)); $store.SaveList((StateOf $a, $b))
$strayId = [ClipboardPanel.Clip]::NewId()
$store.SaveClip($strayId, (NewPayload 'stray'), [byte[]](1, 2))
[IO.File]::WriteAllText("$folder\clips\note.txt", 'not a clip')
$store.RemoveStrays((StateOf $a, $b))
Check 'stray clip removed' (Test-Path "$folder\clips\$strayId.dat") $false
Check 'stray thumbnail removed' (Test-Path "$folder\clips\$strayId.thumb.dat") $false
Check 'listed clip kept' (Test-Path "$folder\clips\$($b.Id).dat") $true
Check 'other files kept' (Test-Path "$folder\clips\note.txt") $true

$lock = [IO.File]::Open("$folder\list.dat", 'Open', 'Read', 'None')
try { Check 'a locked list is an error, not damage' (Throws { $store.Load() }) 'IOException' } finally { $lock.Dispose() }
Check 'and is left alone' $store.Load().Clips.Count 2

Halve "$folder\list.dat"; Halve "$folder\list.bak"
$l = $store.Load()
Check 'both damaged: starts empty' $l.Clips.Count 0
Check 'both damaged: says so' $l.SetAside $true
Check 'list set aside' (Test-Path "$folder\list.dat.bad") $true
Check 'backup set aside' (Test-Path "$folder\list.bak.bad") $true
$store.RemoveStrays($l)
Check 'no clips deleted' (Test-Path "$folder\clips\$($b.Id).dat") $true
$store.SaveList((StateOf @())); $l = $store.Load()
Check 'next start is normal' $l.SetAside $false
$store.RemoveStrays($l)
Check 'still no clips deleted next time' (Test-Path "$folder\clips\$($b.Id).dat") $true
Halve "$folder\list.dat"; [void]$store.Load()
Check 'a second damaged list does not replace the first' (@(Get-ChildItem $folder -Filter 'list.dat.bad*').Count) 2
$store.Delete($b.Id)
Check 'delete' (Test-Path "$folder\clips\$($b.Id).dat") $false
$store.Dispose()
