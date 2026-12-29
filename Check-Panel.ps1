# A quick look at how Clipboard Panel is doing. It only reads: it changes nothing, saves nothing, and never shows
# what's in a clip.
#
# Run in Windows PowerShell:  .\Check-Panel.ps1
# -Phrase "some words"  also looks for those words, unencrypted, in every file of the panel. Copy a made-up phrase first and
#                       use that. Don't use a real password: PowerShell keeps a history of what's typed.
param(
    [string]$Phrase,
    [string]$Folder = "$env:LOCALAPPDATA\ClipboardPanel",
    [string]$Program = "$env:LOCALAPPDATA\Programs\Clipboard Panel\ClipboardPanel.exe",
    # Tests replace this.
    [scriptblock]$FindCrashes = {
        try { $found = Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = 'Application Error', 'Application Hang'; StartTime = [DateTime]::Now.AddDays(-7) } -ErrorAction Stop }
        catch { if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { return }; throw }
        $found | Where-Object { "$($_.Properties[0].Value)" -eq 'ClipboardPanel.exe' } | ForEach-Object { [pscustomobject]@{ When = $_.TimeCreated; What = $(if ($_.ProviderName -like '*Hang') { 'hang' } else { 'crash' }) } }
    }
)
$ErrorActionPreference = 'Stop'
$us = [Globalization.CultureInfo]::InvariantCulture
function Say([string]$Name, [string[]]$Words) { foreach ($w in $Words) { $Name.PadRight(17) + $w; $Name = '' } }
function Many([int]$N, [string]$One, [string]$Several) { if ($N) { "$N $(if ($N -eq 1) { $One } else { $Several })" } }
function Files([string]$Where, [string]$Filter = '*') { if (Test-Path -LiteralPath $Where) { Get-ChildItem -LiteralPath $Where -Filter $Filter -Recurse -File -Force } }

"Clipboard Panel check, $([DateTime]::Now.ToString('MM/dd/yyyy h:mm tt', $us))"

Add-Type -Namespace ClipboardPanelCheck -Name Used -MemberDefinition '[DllImport("user32.dll")] public static extern int GetGuiResources(IntPtr process, int kind);'
$running = @(Get-Process ClipboardPanel -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq (Get-Process -Id $PID).SessionId -and $_.Path -eq $Program } | ForEach-Object {
    $up = [DateTime]::Now - $_.StartTime
    "running for $([int][Math]::Floor($up.TotalDays)) days and $($up.Hours) hours, $([int]($_.PrivateMemorySize64 / 1MB)) MB, GDI $([ClipboardPanelCheck.Used]::GetGuiResources($_.Handle, 0)), USER $([ClipboardPanelCheck.Used]::GetGuiResources($_.Handle, 1)), handles $($_.HandleCount)"
})
Say 'Program' $(if ($running) { $running } else { 'not running' })

try {
    $crashes = @(& $FindCrashes)
    Say 'Crashes, hangs' $(if ($crashes) { @("$($crashes.Count) in the last 7 days") + @($crashes | ForEach-Object { "$($_.When.ToString('MM/dd/yyyy h:mm tt', $us))  $($_.What)" }) } else { 'none in the last 7 days' })
}
catch { Say 'Crashes, hangs' "Windows' log couldn't be read" }

$version = if (Test-Path -LiteralPath $Program) { "version $([Diagnostics.FileVersionInfo]::GetVersionInfo($Program).FileVersion)" } else { 'not installed' }
$clips = @(Files "$Folder\clips"); $size = ($clips | Measure-Object Length -Sum).Sum
Say 'Panel' "$version, $(if (Test-Path -LiteralPath "$Folder\panel.lock") { 'open' } else { 'closed' }), $(@($clips | Where-Object Name -match '^[0-9a-f]{32}\.dat$').Count) saved clips, $(if ($size -ge 1MB) { "$([Math]::Round($size / 1MB, 1)) MB" } else { "$([int][Math]::Ceiling($size / 1KB)) KB" })"

$left = @(
    Many @(Files $Folder 'see-*' | Where-Object LastWriteTime -lt ([DateTime]::Now.AddMinutes(-1))).Count 'see-through picture' 'see-through pictures'
    Many @(Files "$Folder\open" | Where-Object LastWriteTime -lt ([DateTime]::Now.AddDays(-1).AddHours(-1))).Count 'temporary copy' 'temporary copies'   # they're cleared once an hour
    Many @(Files $Folder '*.bad*').Count 'damaged list' 'damaged lists'
) | Where-Object { $_ }
Say 'Left behind' $(if ($left) { $left -join ', ' } else { 'nothing' })

if (-not $Phrase) { Say 'Encrypted' 'not checked. Copy a made-up phrase, then run this with -Phrase "that phrase"' }
elseif ($Phrase.Trim().Length -lt 6) { Say 'Encrypted' 'not checked. Use at least 6 letters, or it could be found by chance' }
else {
    # As text is usually saved: one byte a letter, or two.
    $bytes = [Text.Encoding]::GetEncoding(28591); $want = 'UTF8', 'Unicode' | ForEach-Object { $bytes.GetString([Text.Encoding]::$_.GetBytes($Phrase.Trim())) }
    $looked = 0; $closed = 0; $found = @()
    foreach ($where in $Folder, (Split-Path $Program)) {
        foreach ($f in Files $where) {
            if ($f.Name -eq 'panel.lock') { continue }   # empty, and held by the panel while it's open
            try { $s = [IO.File]::Open($f.FullName, 'Open', 'Read', 'ReadWrite, Delete') } catch [IO.FileNotFoundException] { continue } catch { $closed++; continue }
            try { $all = New-Object byte[] $s.Length; $at = 0; while ($at -lt $all.Length -and ($n = $s.Read($all, $at, $all.Length - $at))) { $at += $n } } finally { $s.Dispose() }
            $looked++; $text = $bytes.GetString($all)
            if ($want | Where-Object { $text.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -ge 0 }) { $found += (Split-Path $where -Leaf) + $f.FullName.Substring($where.Length) }
        }
    }
    $unread = if ($closed) { ", but $closed couldn't be read" }
    Say 'Encrypted' $(if ($found) { @("FOUND unencrypted in$($unread):") + $found } else { "your words aren't in any of the $looked files$unread" })
}
