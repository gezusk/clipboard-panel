# Runs the page in Windows' own Internet Explorer engine, with a stand-in helper.
# Run in Windows PowerShell 5.1:  powershell -Sta -File PageTests.ps1 [-Page <folder with main.html>] [-Picture <png to save>] [-Dll <helper>]
param([string]$Page = (Join-Path $PSScriptRoot '..\src\page'), [string]$Picture, [string]$Dll,
    [string[]]$Mode = @('gadget', 'normal', 'keys', 'sort', 'size', 'look', 'fade', 'broken', 'open', 'real'))
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'PageHost.ps1')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('ClipboardPanelPage-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory $tmp)
$failed = 0
try {
    if (-not (Test-Path "$Page\main.html")) { "FAIL  page not found: $Page\main.html"; exit 1 }
    Copy-Item "$Page\main.css", "$PSScriptRoot\page-test.js" $tmp
    $script = [IO.File]::ReadAllText("$Page\main.js"); if (([regex]::Matches($script, 'window\.external')).Count -ne 1) { throw 'main.js does not ask for its helper as expected.' }
    [IO.File]::WriteAllText("$tmp\main.js", $script.Replace('window.external', 'window.theHelper()'))
    if (Test-Path "$Page\images") { Copy-Item "$Page\images" $tmp -Recurse }
    $html = [IO.File]::ReadAllText("$Page\main.html")
    $tag = '<script type="text/javascript" src="main.js"></script>'
    if (-not $html.Contains($tag)) { throw 'main.html does not load main.js as expected.' }
    $html = $html.Replace($tag, '<script type="text/javascript" src="page-test.js"></script>' + $tag).Replace('<body', '<body style="background:#1d252d"')

    # A thumbnail as large as real ones get.
    $b = New-Object Drawing.Bitmap 384, 192; $g = [Drawing.Graphics]::FromImage($b); $rnd = New-Object Random 1
    $g.Clear([Drawing.Color]::SkyBlue)
    1..4000 | ForEach-Object { $c = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb($rnd.Next(60, 120), $rnd.Next(120, 200), $rnd.Next(90, 160))); $g.FillRectangle($c, $rnd.Next(384), $rnd.Next(110, 192), 5, 3); $c.Dispose() }
    $m = New-Object IO.MemoryStream; $b.Save($m, [Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $b.Dispose()
    [IO.File]::AppendAllText("$tmp\page-test.js", "`nvar BIG = 'data:image/png;base64,$([Convert]::ToBase64String($m.ToArray()))';")

    [Dropper]::StayBack()
    foreach ($m1 in $Mode | Where-Object { $_ -ne 'real' }) {
        [IO.File]::WriteAllText("$tmp\$m1.html", $html.Replace('<script type="text/javascript" src="page-test.js">', "<script>var MODE = '$m1';</script><script type=""text/javascript"" src=""page-test.js"">"))
        $web = New-Object Windows.Forms.WebBrowser
        $web.ScriptErrorsSuppressed = $true; $web.ScrollBarsEnabled = $false; $web.Width = 280; $web.Height = 1000
        if ($m1 -eq 'size') { $web.Width = 720; $web.Height = 1400 }
        $form = New-Object Windows.Forms.Form   # never shown
        $form.Controls.Add($web); [void]$web.Handle
        $web.Navigate("$tmp\$m1.html")
        $failed += Get-Report $web $m1
        if ($Picture -and $m1 -eq 'normal') {
            foreach ($view in 'text', 'media', 'filters', 'days', 'search', 'labels', 'pinned', 'paused') {
                [void]$web.Document.InvokeScript('showFor', @($view))
                1..30 | ForEach-Object { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 15 }
                [PageView]::Save($web.Document.DomDocument, 280, 1000, ($Picture -replace '\.png$', "-$view.png"))
            }
        }
        if ($m1 -eq 'size' -and (Test-Path "$Page\images\panel.png")) {
            # A press falls through a fully see-through spot, so what's grabbed must be faint, not clear.
            $edge = New-Object Drawing.Bitmap "$Page\images\edge.png"; $grip = New-Object Drawing.Bitmap "$Page\images\grip.png"
            $clear = 0; foreach ($p in $edge, $grip) { for ($i = 0; $i -lt $p.Width; $i++) { for ($j = 0; $j -lt $p.Height; $j++) { if (-not $p.GetPixel($i, $j).A -and -not ($p -eq $grip -and $i -ge 14 -and $j -ge 14)) { $clear++ } } } }
            if ($clear) { "FAIL  size: the strips can be grabbed  ($clear clear pixels)"; $failed++ } else { 'PASS  size: the strips can be grabbed' }
            $edge.Dispose(); $grip.Dispose()
        }
        if ($Picture -and $m1 -eq 'size') {
            foreach ($s in '220x500', '280x1000', '700x620') {
                $w, $h = $s.Split('x'); $web.Width = [int]$w; $web.Height = [int]$h; [void]$web.Document.InvokeScript('showSize', @([int]$w, [int]$h))
                1..60 | ForEach-Object { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 15 }
                [PageView]::Save($web.Document.DomDocument, [int]$w, [int]$h, ($Picture -replace '\.png$', "-size-$s.png"))
            }
        }
        $web.Dispose(); $form.Dispose()
    }

    if ($Dll -and $Mode -contains 'real') {
        # The real page with the real helper, and a stand-in clipboard.
        [void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes($Dll))
        function Check([string]$Name, $Actual, $Expected) {
            if ("$Actual" -ceq "$Expected") { "PASS  $Name" } else { "FAIL  $Name  (expected '$Expected', got '$Actual')"; $script:failed++ }
        }
        [IO.File]::WriteAllText("$tmp\real.html", $html.Replace('<script type="text/javascript" src="page-test.js">', "<script>var MODE = 'real';</script><script type=""text/javascript"" src=""page-test.js"">"))
        . (Join-Path $PSScriptRoot 'MadeUp.ps1')
        $panel = NewPanel; $script:answer = 1; $panel.DataFolder = "$tmp\saved"
        $web = New-Object Windows.Forms.WebBrowser
        $web.ScriptErrorsSuppressed = $true; $web.Width = 280; $web.Height = 1000; $web.ObjectForScripting = $panel
        $form = New-Object Windows.Forms.Form; $form.Controls.Add($web); [void]$web.Handle
        function Showing([string]$Want) {
            $t = [Diagnostics.Stopwatch]::StartNew(); $now = $null
            while ($now -cne $Want -and $t.Elapsed.TotalSeconds -lt 6) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 20; $now = $web.Document.InvokeScript('showing') }
            $now
        }
        function Do-It([string]$What) { [void]$web.Document.InvokeScript('press', @($What)) }
        function CopyIn([string]$Text) { $d = New-Object Windows.Forms.DataObject; $d.SetData('UnicodeText', $false, $Text); $script:incoming = $d; $panel.Recorder.Changed() }
        $web.Navigate("$tmp\real.html")
        $t = [Diagnostics.Stopwatch]::StartNew(); while ($web.ReadyState -ne 'Complete' -and $t.Elapsed.TotalSeconds -lt 10) { [Windows.Forms.Application]::DoEvents() }
        $top = [Dropper]::Outermost($web.Handle); $script:inFront = $top; Check 'together: the helper knows its own window' $panel.InFront() $true; $script:inFront = [IntPtr]::Zero; Check 'together: and when it is not in front' $panel.InFront() $false
        CopyIn 'one'; Check 'together: a copy appears' (Showing 'one') 'one'
        CopyIn '<b>two</b>'; Check 'together: the next one' (Showing '<b>two</b>,one') '<b>two</b>,one'
        Do-It 'copy 1'; Pump { $script:written }; Check 'together: a press copies' $script:written.GetData('UnicodeText', $false) 'one'
        Check 'together: and moves it up' (Showing 'one,<b>two</b>') 'one,<b>two</b>'
        $script:choose = 'Pin'; Do-It 'menu 0'; Check 'together: right-click, Pin' (Showing '<b>two</b>') '<b>two</b>'
        Do-It 'tab pinned'; Check 'together: Pinned tab' (Showing 'one') 'one'
        $script:choose = 'Unpin'; Do-It 'menu 0'; [void](Showing ''); Do-It 'tab text'; Check 'together: right-click, Unpin' (Showing 'one,<b>two</b>') 'one,<b>two</b>'
        $script:choose = 'Pin'; Do-It 'menu 0'; [void](Showing '<b>two</b>'); Do-It 'tab pinned'; $script:choose = 'Delete'; $script:question = $null; [void](Showing 'one'); Do-It 'menu 0'
        $t = [Diagnostics.Stopwatch]::StartNew(); while (-not $script:question -and $t.Elapsed.TotalSeconds -lt 5) { [Windows.Forms.Application]::DoEvents() }
        Check 'together: right-click, Delete on a pinned clip asks' "$($script:question) $(Showing 'one')" 'Delete this pinned clip? Delete,Cancel one'
        $script:answer = 0; Do-It 'delete 0'; Check 'together: middle-click on a pinned clip, then yes' (Showing '') ''
        Do-It 'tab text'; CopyIn 'one'; [void](Showing 'one,<b>two</b>')
        $script:choose = 'Delete'; Do-It 'menu 1'; Check 'together: right-click, Delete' (Showing 'one') 'one'
        $dots = [string][char]0x2022 * 12
        CopyIn 'Tr0ub4dor&3'; Check 'together: password-like' (Showing "$dots,one") "$dots,one"
        Do-It 'keep 0'; Check 'together: keep' (Showing 'Tr0ub4dor&3,one') 'Tr0ub4dor&3,one'
        Do-It 'icon 0'; Pump { Noted }; Check 'together: the icon opens' ((Noted) -like 'run *\Clip.txt') $true
        Do-It 'tab text'; [void](Showing 'Tr0ub4dor&3,one')
        $script:inFront = $top; Do-It 'type troub'; Check 'together: search' (Showing '') ''
        Do-It 'type R0UB'; Check 'together: search again' (Showing 'Tr0ub4dor&3') 'Tr0ub4dor&3'
        $script:written = $null; $script:keysPressed = 0; $script:toFront.Invoke($top); $panel.Paster.InFront = { $top }; Do-It 'key 13'; Pump { $script:keysPressed }
        Check 'together: Enter pastes' "$($script:written.GetData('UnicodeText', $false)) $($script:keysPressed)" 'Tr0ub4dor&3 1'; Check 'together: and the list is back' (Showing 'Tr0ub4dor&3,one') 'Tr0ub4dor&3,one'
        $script:inFront = [IntPtr]::Zero
        Do-It 'pause'; Check 'together: pause' (Showing 'Tr0ub4dor&3,one (paused)') 'Tr0ub4dor&3,one (paused)'
        # See-through, with the page really drawn into the picture.
        $panel.PageFolder = "$tmp\page"; $script:over = $false; $panel.MouseOver = { $script:over }; $script:shown = $null; $script:hidden = $null
        $panel.ShowPicture = { param($pixels, $size) $script:shown = $pixels; $script:shownSize = $size; $true }; $panel.HidePage = { param($on) $script:hidden = $on }
        [void]$panel.TryLook('{"style":{"clear":50}}'); Pump { $script:hidden }
        $bits = if ($script:shown) { [ClipboardPanel.SeeThrough]::Picture($script:shown, $script:shownSize) } else { New-Object Drawing.Bitmap 280, 1000 }
        $words = 0; for ($x = 48; $x -lt 200; $x++) { for ($y = 85; $y -lt 190; $y++) { $q = $bits.GetPixel($x, $y); if ($q.A -gt 240 -and $q.R -gt 200) { $words++ } } }
        Check 'together: see-through, the empty part of the panel' "$($bits.GetPixel(140, 800))" 'Color [A=128, R=29, G=37, B=45]'
        Check 'together: and the words stay solid' ($words -gt 60) $true
        Check 'together: the search box too' $bits.GetPixel(120, 12).A 255
        Check 'together: the page is hidden, and no picture was written anywhere' "$($script:hidden) $(@(Get-ChildItem $tmp -Recurse -Filter 'see-*').Count)" 'True 0'
        if ($Picture) { $bits.Save(($Picture -replace '\.png$', '-see.png')) }; $bits.Dispose()
        [void]$web.Document.InvokeScript('closePage')
        Check 'together: closing the panel saves and lets go' ((Test-Path "$tmp\saved\list.dat") -and -not (Test-Path "$tmp\saved\panel.lock")) $true
        $web.Dispose(); $form.Dispose()
    }
}
finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
if ($failed) { "$failed failed"; exit 1 }
'All page tests passed'
