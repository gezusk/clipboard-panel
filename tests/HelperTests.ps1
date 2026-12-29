# Tests the helper with made-up clips in a temporary folder.
# It never reads or changes the real clipboard or %LOCALAPPDATA%\ClipboardPanel.
# The parts don't depend on each other, so build.ps1 runs them at the same time.
# -ShowMenus also opens real menus at the mouse pointer and takes the keyboard for a moment, so ask whoever is at the PC first.
# Run in Windows PowerShell 5.1:  powershell -Sta -File HelperTests.ps1 -Dll <path to ClipboardPanel.dll>
param([Parameter(Mandatory)][string]$Dll, [string[]]$Part = @('Rules', 'Store', 'History', 'Recorder', 'Press', 'Opener', 'Drag', 'ClipFont', 'Preview', 'Search', 'Hotkey', 'Paster', 'Ready', 'Filter', 'Group', 'Settings', 'Sizer', 'Look', 'Wallpaper', 'SeeThrough', 'Panel', 'Placement', 'Move', 'Setup'), [switch]$ShowMenus)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$failed = 0
$passed = 0
function Check([string]$Name, $Actual, $Expected) {
    if ("$Actual" -ceq "$Expected") { $script:passed++; "PASS  $Name" }
    else { "FAIL  $Name  (expected '$Expected', got '$Actual')"; $script:failed++ }
}
# The best of five tries, in ms, so other work on the PC doesn't count.
function Fastest([scriptblock]$Do) { $best = [int]::MaxValue; foreach ($try in 1..5) { $t = [Diagnostics.Stopwatch]::StartNew(); [void](& $Do); $best = [Math]::Min($best, [int]$t.ElapsedMilliseconds) }; $best }
function Throws([scriptblock]$Do) {
    try { [void](& $Do); 'nothing' } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; $e.GetType().Name }
}

if (-not (Test-Path $Dll)) { "FAIL  helper not found: $Dll"; exit 1 }
# Load from memory so the file isn't locked for the next build.
[void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Dll))
$root = Join-Path ([IO.Path]::GetTempPath()) ('ClipboardPanelTests-' + [guid]::NewGuid().ToString('N'))
function Utc($Y, $Mo, $D, $H, $Mi, $S) { New-Object DateTime $Y, $Mo, $D, $H, $Mi, $S, ([DateTimeKind]::Utc) }
function NewFolder { Join-Path $root ([guid]::NewGuid().ToString('N')) }

try {
    . (Join-Path $PSScriptRoot 'MadeUp.ps1')
    foreach ($p in $Part) { . (Join-Path $PSScriptRoot "${p}Tests.ps1") }
}
catch { "FAIL  stopped by an error: $_ $($_.InvocationInfo.PositionMessage)"; $failed++ }
finally {
    if ($store) { $store.Dispose() }
    if (Test-Path $root) { Remove-Item $root -Recurse -Force }
}

if ($failed) { "$failed failed, $passed passed"; exit 1 }
"All $passed passed"
