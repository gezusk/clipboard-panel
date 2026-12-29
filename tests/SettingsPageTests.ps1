# Runs the settings window's page in Windows' own Internet Explorer engine, with a stand-in helper, and then with the real helper.
# Run in Windows PowerShell 5.1:  powershell -Sta -File SettingsPageTests.ps1 [-Page <folder with settings.html>] [-Picture <png to save>] [-Dll <helper>]
param([string]$Page = (Join-Path $PSScriptRoot '..\src\page'), [string]$Picture, [string]$Dll, [string[]]$Mode = @('normal', 'never', 'cancel', 'gone', 'broken', 'colors', 'font', 'many', 'wallpaper', 'real'))
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'PageHost.ps1')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('ClipboardPanelPage-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory $tmp)
$failed = 0
function Open-Page([string]$Name, $Helper) {
    [IO.File]::WriteAllText("$tmp\$Name.html", $html.Replace($tag, "<script>var MODE = '$Name';</script><script type=""text/javascript"" src=""settings-test.js""></script>$tag"))
    $script:web = New-Object Windows.Forms.WebBrowser
    $web.ScriptErrorsSuppressed = $true; $web.ScrollBarsEnabled = $false; $web.Width = 300; $web.Height = 400   # as in the settings window
    if ($Helper) { $web.ObjectForScripting = $Helper }
    $script:form = New-Object Windows.Forms.Form; $form.Controls.Add($web); [void]$web.Handle   # never shown
    $web.Navigate("$tmp\$Name.html")
}
function Wait-Page([int]$Ms) { $t = [Diagnostics.Stopwatch]::StartNew(); while ($t.ElapsedMilliseconds -lt $Ms -or $web.ReadyState -ne 'Complete') { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 15 } }
function Snap([string]$Name) { $web.Height = [int]($web.Document.InvokeScript('high')); [Windows.Forms.Application]::DoEvents(); [PageView]::Save($web.Document.DomDocument, 300, $web.Height, ($Picture -replace '\.png$', "-settings-$Name.png")) }
try {
    if (-not (Test-Path "$Page\settings.html")) { "FAIL  page not found: $Page\settings.html"; exit 1 }
    Copy-Item "$Page\settings.css", "$PSScriptRoot\settings-test.js" $tmp
    $script = [IO.File]::ReadAllText("$Page\settings.js"); if (([regex]::Matches($script, 'window\.external')).Count -ne 1) { throw 'settings.js does not ask for its helper as expected.' }
    [IO.File]::WriteAllText("$tmp\settings.js", $script.Replace('window.external', 'window.theHelper()'))
    if (Test-Path "$Page\images") { Copy-Item "$Page\images" $tmp -Recurse }
    $html = [IO.File]::ReadAllText("$Page\settings.html"); $tag = '<script type="text/javascript" src="settings.js"></script>'
    if (-not $html.Contains($tag)) { throw 'settings.html does not load settings.js as expected.' }
    [Dropper]::StayBack()
    foreach ($m in $Mode | Where-Object { $_ -ne 'real' }) {
        Open-Page $m
        $failed += Get-Report $web $m
        if ($Picture -and $m -in 'normal', 'never', 'colors') { Snap $m }
        $web.Dispose(); $form.Dispose()
    }
    if ($Dll -and $Mode -contains 'real') {
        [void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Dll))
        function Check([string]$Name, $Actual, $Expected) { if ("$Actual" -ceq "$Expected") { "PASS  settings together: $Name" } else { "FAIL  settings together: $Name  (expected '$Expected', got '$Actual')"; $script:failed++ } }
        . (Join-Path $PSScriptRoot 'MadeUp.ps1')
        $panel = NewPanel; [void]$panel.Start("$tmp\saved")
        1..14 | ForEach-Object { SendText $panel "made-up $_" }
        Open-Page 'real' $panel; Wait-Page 500
        $doc = $web.Document
        Check 'shows what is saved' "$($doc.GetElementById('days').GetAttribute('value')) $($doc.GetElementById('clips').GetAttribute('value')) $($doc.GetElementById('keys').GetAttribute('value'))" '30 500 Ctrl + `'
        [void]$doc.InvokeScript('set', @('clips', '12')); Wait-Page 700
        Check 'the real count' $doc.InvokeScript('words', @('warn')) 'Saving this will clear 2 older clips now.'
        $doc.GetElementById('on').SetAttribute('checked', ''); [void]$doc.InvokeScript('away')
        if ($Picture) { Snap 'warning' }
        Check 'nothing cleared yet' (View $panel).total 14
        [void]$doc.InvokeScript('page', @('colors')); Wait-Page 200; [void]$doc.InvokeScript('set', @('code', '#F6F1E6')); Wait-Page 300
        Check 'a color shows on the panel at once' (($panel.Appearance() | ConvertFrom-Json).colors.'#1d252d') '#f6f1e6'
        if ($Picture) { Snap 'colors' }
        [void]$doc.InvokeScript('page', @('font')); Wait-Page 400
        Check 'the PC''s own fonts' ($doc.GetElementById('fonts').InnerText -match 'Segoe UI') $true
        if ($Picture) { Snap 'font' }
        [void]$doc.InvokeScript('page', @('background')); Wait-Page 300
        Check 'the real small pictures' $doc.GetElementById('wall-wood').GetElementsByTagName('img').Count 1
        $doc.GetElementById('fit').SetAttribute('value', 'fit'); [void]$doc.InvokeScript('press', @($doc.GetElementById('wall-dusk').DomElement)); Wait-Page 400
        Check 'a wallpaper shows on the panel at once' (($panel.Appearance() | ConvertFrom-Json).colors.'#1d252d' -ne '#f6f1e6') $true
        $doc.GetElementById('fit').SetAttribute('value', 'fill'); [void]$doc.InvokeScript('at', @('through', 134, 5)); Wait-Page 300
        if ($Picture) { Snap 'background' }
        [void]$doc.InvokeScript('close', @($true)); $r = $panel.ReadSettings() | ConvertFrom-Json
        Check 'OK saves and clears' "$((View $panel).total) $($r.mostClips) $($r.clearDays) $($r.shortcut)" '12 12 30 Ctrl + `'
        Check 'and the look' "$($r.style.background) $($r.style.wallpaper) $($r.style.fit) $($r.style.clear)" '#F6F1E6 dusk fill 55'
        $web.Dispose(); $form.Dispose(); $panel.Stop()
    }
}
finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
if ($failed) { "$failed failed"; exit 1 }
'All settings page tests passed'
