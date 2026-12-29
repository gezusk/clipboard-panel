# Tests Check-Panel.ps1 on made-up folders. The real panel, its clips and Windows' log are never looked at.
param([string]$Dll) # build.ps1 gives this to every part. It isn't needed here.
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot '..\Check-Panel.ps1'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('ClipboardPanelCheck-' + [guid]::NewGuid().ToString('N'))
$passed = 0; $failed = 0
function Check([string]$Name, $Actual, $Expected) { if ("$Actual" -ceq "$Expected") { "PASS  $Name"; $script:passed++ } else { "FAIL  $Name  (expected '$Expected', got '$Actual')"; $script:failed++ } }
function Put([string]$Path, [byte[]]$Bytes, [double]$MinutesOld) { [void][IO.Directory]::CreateDirectory((Split-Path $Path)); [IO.File]::WriteAllBytes($Path, $Bytes); (Get-Item $Path).LastWriteTime = [DateTime]::Now.AddMinutes(-$MinutesOld) }
function Run([hashtable]$More) { $a = @{ Folder = "$tmp\saved"; Program = "$tmp\program\ClipboardPanel.exe"; FindCrashes = { } }; foreach ($k in $More.Keys) { $a[$k] = $More[$k] }; @(& $script @a) }
function Line($Page, [string]$Name) { $on = $false; ($Page | ForEach-Object { if ($_ -match '^\S') { $on = $_.StartsWith($Name) }; if ($on) { $_.Substring(17).Trim() } }) -join ' / ' }
# Folders by name only: Windows updates the time it lists for a folder when the folder is next opened, whoever opens it.
function Look-Of { (Get-ChildItem $tmp -Recurse -Force | Sort-Object FullName | ForEach-Object { if ($_.PSIsContainer) { $_.FullName } else { "$($_.FullName) $($_.Length) $($_.LastWriteTimeUtc.Ticks) $((Get-FileHash $_.FullName).Hash)" } }) -join "`n" }
try {
    $sealed = [byte[]](1..200 | ForEach-Object { ($_ * 37) % 256 })
    foreach ($n in 1..3) { Put "$tmp\saved\clips\$("$n" * 32).dat" $sealed 5 }; Put "$tmp\saved\clips\$('1' * 32).thumb.dat" $sealed 5
    Put "$tmp\saved\list.dat" $sealed 5; [void](New-Item -ItemType Directory "$tmp\program"); Add-Type -OutputAssembly "$tmp\program\ClipboardPanel.exe" -OutputType ConsoleApplication -TypeDefinition '[assembly: System.Reflection.AssemblyVersion("2.0.361.1")] public static class P { public static void Main() { } }'
    Put "$tmp\saved\page\look\panel-1x1.png" $sealed 5; Put "$tmp\saved\page\look\see-1.png" $sealed 0; Put "$tmp\saved\open\$('a' * 32)\Clip.txt" $sealed 60
    '== A healthy panel'
    $before = Look-Of; $page = Run @{ Phrase = 'purple elephant 42' }
    Check 'the panel' (Line $page 'Panel') 'version 2.0.361.1, closed, 3 saved clips, 1 KB'
    Check 'no crashes' (Line $page 'Crashes') 'none in the last 7 days'
    Check 'a new picture and a copy from an hour ago aren''t left behind' (Line $page 'Left behind') 'nothing'
    Check 'the words aren''t in any file' (Line $page 'Encrypted') "your words aren't in any of the 9 files"
    Check 'it changes nothing' ((Look-Of) -ceq $before) $true
    Check 'without words, it says how' ((Line (Run @{}) 'Encrypted') -like 'not checked*-Phrase*') $true
    Check 'words that are too short' ((Line (Run @{ Phrase = 'abc' }) 'Encrypted') -like 'not checked*') $true
    $lock = [IO.File]::Open("$tmp\saved\panel.lock", 'Create', 'ReadWrite', 'None'); $page = Run @{ Phrase = 'purple elephant 42' }; $lock.Dispose(); [IO.File]::Delete("$tmp\saved\panel.lock")
    Check 'while the panel is open' "$(Line $page 'Panel') / $(Line $page 'Encrypted')" "version 2.0.361.1, open, 3 saved clips, 1 KB / your words aren't in any of the 9 files"
    '== Things to find'
    Put "$tmp\saved\page\look\see-2.png" $sealed 2; Check 'an old see-through picture' (Line (Run @{}) 'Left behind') '1 see-through picture'; [IO.File]::Delete("$tmp\saved\page\look\see-2.png")
    Put "$tmp\saved\open\$('b' * 32)\Clip.png" $sealed 1560; Put "$tmp\saved\open\$('c' * 32)\Clip.txt" $sealed 1560; Put "$tmp\saved\list.dat.bad" $sealed 5
    Check 'old temporary copies and a damaged list' (Line (Run @{}) 'Left behind') '2 temporary copies, 1 damaged list'
    foreach ($e in 'UTF8', 'Unicode') { Put "$tmp\saved\oops.txt" ([Text.Encoding]::$e.GetBytes('x my Purple Elephant 42 here')) 5; $page = Run @{ Phrase = 'purple elephant 42' }; Check "words saved unencrypted ($e)" (Line $page 'Encrypted') 'FOUND unencrypted in: / saved\oops.txt'; Check 'and they aren''t repeated' (($page -join ' ') -match 'elephant') $false }
    $held = [IO.File]::Open("$tmp\saved\oops.txt", 'Open', 'ReadWrite', 'None'); $page = Run @{ Phrase = 'purple elephant 42' }; $held.Dispose(); Check 'a file that can''t be read is said, not skipped quietly' ((Line $page 'Encrypted') -like "*1 couldn't be read*") $true
    Check 'crashes' (Line (Run @{ FindCrashes = { [pscustomobject]@{ When = [DateTime]'2026-12-27 19:45'; What = 'crash' }; [pscustomobject]@{ When = [DateTime]'2026-12-26 08:01'; What = 'hang' } } }) 'Crashes') '2 in the last 7 days / 12/27/2026 7:45 PM  crash / 12/26/2026 8:01 AM  hang'
    Check 'a log that can''t be read isn''t called healthy' (Line (Run @{ FindCrashes = { throw 'made up' } }) 'Crashes') "Windows' log couldn't be read"
    Check 'no panel at all' (Line (@(& $script -Folder "$tmp\none" -Program "$tmp\none\none.exe" -FindCrashes { })) 'Panel') 'not installed, closed, 0 saved clips, 0 KB'
}
catch { "FAIL  stopped by an error: $_ $($_.InvocationInfo.PositionMessage)"; $failed++ }
finally { if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force } }
if ($failed) { "$failed failed, $passed passed"; exit 1 }
"All $passed passed"
