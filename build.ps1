# Builds dist\ClipboardPanel.gadget. Run in Windows PowerShell 5.1. Installs nothing.
# -Picture: a .png name for pictures of the finished page. -SignWith: a script of your own that signs one file,
# given as -Path. Then the helper and the gadget are signed. A zip can't be signed, so a signed gadget is packed as a cab, which
# the sidebar also opens. Mind that a signature shows everything in the certificate to anyone who has the file.
# -AtOnce: how many test programs run side by side. Too many for the PC, and the checks that measure time fail.
param([string]$Picture, [string]$SignWith, [int]$AtOnce = 2 * [Environment]::ProcessorCount)
$ErrorActionPreference = 'Stop'
$src = Join-Path $PSScriptRoot 'src'
$dist = Join-Path $PSScriptRoot 'dist'
$work = Join-Path ([IO.Path]::GetTempPath()) ('ClipboardPanel-' + [guid]::NewGuid().ToString('N'))
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$utf8 = New-Object Text.UTF8Encoding $false
Add-Type -AssemblyName System.Drawing, System.IO.Compression, System.IO.Compression.FileSystem

function Save-Image([string]$Path, [int]$W, [int]$H, [scriptblock]$Draw) {
    $bmp = New-Object Drawing.Bitmap $W, $H
    $g = [Drawing.Graphics]::FromImage($bmp)
    try { $g.SmoothingMode = 'AntiAlias'; & $Draw $g; $bmp.Save($Path, [Drawing.Imaging.ImageFormat]::Png) }
    finally { $g.Dispose(); $bmp.Dispose() }
}
function Add-Signature([string]$Path, [string]$What) {
    & $SignWith -Path $Path
    if ((Get-AuthenticodeSignature $Path).Status -ne 'Valid') { throw "$What was not signed." }
}
function New-Cab([string]$From, [string]$To) {
    $lines = '.OPTION EXPLICIT', ".Set DiskDirectoryTemplate=""$(Split-Path $To)""", ".Set CabinetNameTemplate=$(Split-Path $To -Leaf)", '.Set MaxDiskSize=0', '.Set Cabinet=on', '.Set Compress=on',
        ".Set InfFileName=""$To.inf""", ".Set RptFileName=""$To.rpt"""
    foreach ($f in Get-ChildItem $From -Recurse -File) { $lines += """$($f.FullName)"" ""$($f.FullName.Substring($From.Length + 1))""" }
    [IO.File]::WriteAllLines("$To.txt", $lines)
    $said = & "$env:WINDIR\System32\makecab.exe" /F "$To.txt"
    if ($LASTEXITCODE) { throw "The gadget could not be packed: $said" }
}
function Rounded([single]$X, [single]$Y, [single]$W, [single]$H, [single]$D) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $p.AddArc($X, $Y, $D, $D, 180, 90); $p.AddArc($X + $W - $D, $Y, $D, $D, 270, 90)
    $p.AddArc($X + $W - $D, $Y + $H - $D, $D, $D, 0, 90); $p.AddArc($X, $Y + $H - $D, $D, $D, 90, 90)
    $p.CloseFigure()
    , $p
}

New-Item -ItemType Directory -Path "$work\images" -Force | Out-Null
$made = "$work.$(if ($SignWith) { 'cab' } else { 'zip' })"
try {
    # A new version every build: the first two numbers come from gadget.xml, the rest from the date and time.
    $manifest = [IO.File]::ReadAllText("$src\page\gadget.xml")
    if ($manifest -notmatch '<version>(\d+\.\d+)\.0\.0</version>') { throw 'gadget.xml has no version like 1.0.0.0.' }
    $now = Get-Date
    $version = '{0}.{1}.{2}' -f $Matches[1], ($now.Date - [datetime]'2026-01-01').Days, [int][Math]::Floor($now.TimeOfDay.TotalMinutes)
    [IO.File]::WriteAllText("$work\gadget.xml", ($manifest -replace '<version>.*?</version>', "<version>$version</version>"), $utf8)
    $script = [IO.File]::ReadAllText("$src\page\main.js")
    if (-not $script.Contains('@VERSION@')) { throw 'main.js has no version marker.' }
    [IO.File]::WriteAllText("$work\main.js", $script.Replace('@VERSION@', $version), $utf8)
    Copy-Item "$src\page\main.html", "$src\page\main.css", "$src\page\settings.html", "$src\page\settings.css", "$src\page\settings.js" $work

    $versionFile = "$work.cs"
    [IO.File]::WriteAllText($versionFile, "[assembly: System.Reflection.AssemblyVersion(""$version"")]")
    $code = (Get-ChildItem "$src\helper" -Filter *.cs).FullName
    & $csc /nologo /target:library /platform:x64 /optimize+ /warnaserror+ "/out:$work\ClipboardPanel.dll" `
        /reference:System.dll /reference:System.Core.dll /reference:System.Drawing.dll /reference:System.Windows.Forms.dll `
        /reference:System.Security.dll /reference:System.Web.Extensions.dll $versionFile $code
    if ($LASTEXITCODE) { throw 'The helper did not compile.' }
    if ($SignWith) { Add-Signature "$work\ClipboardPanel.dll" 'The helper' }

    Save-Image "$work\images\panel.png" 280 1000 {
        param($g)
        $shape = Rounded 0.5 0.5 279 999 10
        $fill = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(0x1d, 0x25, 0x2d))
        $edge = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(0x0c, 0x11, 0x15))
        $g.FillPath($fill, $shape); $g.DrawPath($edge, $shape)
        $fill.Dispose(); $edge.Dispose(); $shape.Dispose()
    }
    Save-Image "$work\images\icon.png" 64 64 {
        param($g)
        $dark = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(0x1d, 0x25, 0x2d))
        $amber = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(0xf2, 0xb6, 0x3c))
        $line = New-Object Drawing.Pen ([Drawing.Color]::White), 4
        $board = Rounded 10 8 44 52 10; $clip = Rounded 22 3 20 11 6
        $g.FillPath($dark, $board); $g.FillPath($amber, $clip)
        foreach ($y in 26, 37, 48) { $g.DrawLine($line, 19, $y, 45, $y) }
        $dark.Dispose(); $amber.Dispose(); $line.Dispose(); $board.Dispose(); $clip.Dispose()
    }

    # Icons are drawn on a 24 x 24 grid. The page mode the sidebar needs can't draw them itself.
    $P = { param([single[]]$xy) , [Drawing.PointF[]]@(for ($i = 0; $i -lt $xy.Count; $i += 2) { New-Object Drawing.PointF $xy[$i], $xy[$i + 1] }) }
    $shapes = @{
        text   = { param($g, $pen, $fill)
            $g.DrawPolygon($pen, (& $P 6, 3, 14, 3, 19, 8, 19, 21, 6, 21)); $g.DrawLines($pen, (& $P 14, 3, 14, 8, 19, 8))
            $g.DrawLine($pen, 9, 12, 16, 12); $g.DrawLine($pen, 9, 16, 16, 16) }
        media  = { param($g, $pen, $fill)
            $g.DrawRectangle($pen, 3, 5, 18, 14); $g.DrawEllipse($pen, 6.9, 8.4, 3.2, 3.2); $g.DrawLines($pen, (& $P 4, 18, 9.5, 13, 13, 16, 16, 13.5, 20.5, 17.5)) }
        files  = { param($g, $pen, $fill) $g.DrawPolygon($pen, (& $P 3, 6, 9, 6, 11, 8.5, 21, 8.5, 21, 19, 3, 19)) }
        pinned = { param($g, $pen, $fill) $g.DrawPolygon($pen, (& $P 9, 3, 15, 3, 14, 10, 17.5, 13.5, 6.5, 13.5, 10, 10)); $g.DrawLine($pen, 12, 13.5, 12, 21) }
        web    = { param($g, $pen, $fill)
            $g.DrawEllipse($pen, 3.5, 3.5, 17, 17); $g.DrawLine($pen, 3.5, 12, 20.5, 12)
            $g.DrawBezier($pen, 12, 3.5, 17, 8.5, 17, 15.5, 12, 20.5); $g.DrawBezier($pen, 12, 3.5, 7, 8.5, 7, 15.5, 12, 20.5) }
        play   = { param($g, $pen, $fill) $g.DrawEllipse($pen, 3.5, 3.5, 17, 17); $g.FillPolygon($fill, (& $P 10, 8, 16, 12, 10, 16)) }
        lock   = { param($g, $pen, $fill) $g.DrawRectangle($pen, 5, 11, 14, 9); $g.DrawLine($pen, 8, 11, 8, 8); $g.DrawLine($pen, 16, 8, 16, 11); $g.DrawArc($pen, 8, 4, 8, 8, 180, 180) }
        pause  = { param($g, $pen, $fill) $g.FillRectangle($fill, 7, 5, 3, 14); $g.FillRectangle($fill, 14, 5, 3, 14) }
        search = { param($g, $pen, $fill) $g.DrawEllipse($pen, 4, 4, 11, 11); $g.DrawLine($pen, 13.5, 13.5, 19.5, 19.5) }
        clear  = { param($g, $pen, $fill) $g.DrawLine($pen, 7, 7, 17, 17); $g.DrawLine($pen, 17, 7, 7, 17) }
        funnel = { param($g, $pen, $fill) $g.DrawPolygon($pen, (& $P 4, 5, 20, 5, 14, 12.5, 14, 19, 10, 17, 10, 12.5)) }
        open   = { param($g, $pen, $fill) $g.DrawLines($pen, (& $P 6, 9, 12, 15, 18, 9)) }
        closed = { param($g, $pen, $fill) $g.DrawLines($pen, (& $P 9, 6, 15, 12, 9, 18)) }
        resume = { param($g, $pen, $fill) $g.FillPolygon($fill, (& $P 8, 5, 19, 12, 8, 19)) }
    }
    # An icon of $Size pixels inside an image of $Box pixels, on an optional rounded tile.
    function Save-Icon([string]$File, [string]$Shape, [string]$Color, [int]$Box, [int]$Size, [string]$Tile, [string]$Border) {
        Save-Image "$work\images\$File.png" $Box $Box {
            param($g)
            $c = [Drawing.ColorTranslator]::FromHtml($Color)
            # Nearly invisible fill: the sidebar lets clicks fall through fully clear pixels.
            $g.Clear([Drawing.Color]::FromArgb(3, 255, 255, 255))
            $edge = Rounded 0.5 0.5 ($Box - 1) ($Box - 1) 8
            if ($Tile) { $b = New-Object Drawing.SolidBrush ([Drawing.ColorTranslator]::FromHtml($Tile)); $g.FillPath($b, $edge); $b.Dispose() }
            if ($Border) { $b = New-Object Drawing.Pen ([Drawing.ColorTranslator]::FromHtml($Border)); $g.DrawPath($b, $edge); $b.Dispose() }
            $g.TranslateTransform(($Box - $Size) / 2, ($Box - $Size) / 2); $g.ScaleTransform($Size / 24, $Size / 24)
            $pen = New-Object Drawing.Pen $c, 1.8; $pen.LineJoin = 'Round'; $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
            $fill = New-Object Drawing.SolidBrush $c
            if ($Shape) { & $shapes[$Shape] $g $pen $fill }
            $pen.Dispose(); $fill.Dispose(); $edge.Dispose()
        }
    }
    foreach ($t in 'text', 'media', 'files', 'pinned') { Save-Icon "tab-$t" $t '#9aa8b4' 20 20; Save-Icon "tab-$t-on" $t '#f2b63c' 20 20 }
    foreach ($t in @{ text = '#cfd9e1'; media = '#cfd9e1'; files = '#f0c869'; web = '#86c5f4'; play = '#8fd6a8' }.GetEnumerator()) { Save-Icon "clip-$($t.Key)" $t.Key $t.Value 28 18 '#2c3742' }
    Save-Icon 'clip-tile' $null '#cfd9e1' 28 18 '#2c3742'
    Save-Icon 'clip-lock' 'lock' '#9aa8b4' 28 18
    Save-Icon 'pause' 'pause' '#9aa8b4' 30 16 '#1d252d' '#323d48'
    Save-Icon 'resume' 'resume' '#1a1300' 30 16 '#f2b63c' '#f2b63c'
    # On solid backgrounds: file, shape, line color, background, size of the image, size of the shape.
    foreach ($i in @('clear', 'clear', '#cfd9e1', '#12181e', 20, 16), @('funnel', 'funnel', '#9aa8b4', '#12181e', 20, 16), @('funnel-on', 'funnel', '#f2b63c', '#12181e', 20, 16),
        @('open', 'open', '#cfd9e1', '#232d37', 16, 14), @('closed', 'closed', '#cfd9e1', '#232d37', 16, 14), @('off', 'clear', '#1a1300', '#f2b63c', 16, 16)) {
        Save-Image "$work\images\$($i[0]).png" $i[4] $i[4] {
            param($g)
            $g.Clear([Drawing.ColorTranslator]::FromHtml($i[3])); $g.TranslateTransform(($i[4] - $i[5]) / 2, ($i[4] - $i[5]) / 2); $g.ScaleTransform($i[5] / 24, $i[5] / 24)
            $pen = New-Object Drawing.Pen ([Drawing.ColorTranslator]::FromHtml($i[2])), 2; & $shapes[$i[1]] $g $pen $null; $pen.Dispose()
        }
    }
    foreach ($i in @('pill', '#232d37', '#586675'), @('pill-on', '#f2b63c', '#f2b63c')) {
        Save-Image "$work\images\$($i[0]).png" 270 24 {
            param($g)
            $shape = Rounded 0.5 0.5 269 23 22; $fill = New-Object Drawing.SolidBrush ([Drawing.ColorTranslator]::FromHtml($i[1])); $edge = New-Object Drawing.Pen ([Drawing.ColorTranslator]::FromHtml($i[2]))
            $g.FillPath($fill, $shape); $g.DrawPath($edge, $shape); $shape.Dispose(); $fill.Dispose(); $edge.Dispose()
        }
    }
    foreach ($s in @{ 'search' = '#323d48', '#9aa8b4'; 'search-on' = '#f2b63c', '#cfd9e1' }.GetEnumerator()) {
        Save-Image "$work\images\$($s.Key).png" 643 30 {   # as wide as the widest panel needs
            param($g)
            $g.Clear([Drawing.Color]::FromArgb(3, 255, 255, 255))
            $shape = Rounded 0.5 0.5 642 29 8; $fill = New-Object Drawing.SolidBrush ([Drawing.ColorTranslator]::FromHtml('#12181e')); $edge = New-Object Drawing.Pen ([Drawing.ColorTranslator]::FromHtml($s.Value[0]))
            $g.FillPath($fill, $shape); $g.DrawPath($edge, $shape)
            $g.TranslateTransform(9, 8); $g.ScaleTransform(14 / 24, 14 / 24); $pen = New-Object Drawing.Pen ([Drawing.ColorTranslator]::FromHtml($s.Value[1])), 2.2
            & $shapes['search'] $g $pen $null
            $shape.Dispose(); $fill.Dispose(); $edge.Dispose(); $pen.Dispose()
        }
    }
    Save-Image "$work\images\grip.png" 16 16 {
        param($g)
        $g.Clear([Drawing.Color]::FromArgb(3, 255, 255, 255)); $pen = New-Object Drawing.Pen ([Drawing.ColorTranslator]::FromHtml('#9aa8b4')), 1.4
        $g.DrawLine($pen, 3, 13, 13, 3); $g.DrawLine($pen, 8, 13, 13, 8); $pen.Dispose()
        $g.CompositingMode = 'SourceCopy'; $g.FillRectangle([Drawing.Brushes]::Transparent, 14, 14, 2, 2)   # the panel's rounded corner
    }
    Save-Image "$work\images\edge.png" 8 8 { param($g) $g.Clear([Drawing.Color]::FromArgb(3, 255, 255, 255)) }
    # For the settings window. The square lies over the hue: white fades out to the right, and black in to the bottom.
    Save-Image "$work\images\square.png" 226 118 {
        param($g)
        $g.CompositingQuality = 'HighQuality'
        $area = New-Object Drawing.Rectangle -1, -1, 228, 120
        $white = New-Object Drawing.Drawing2D.LinearGradientBrush $area, ([Drawing.Color]::White), ([Drawing.Color]::FromArgb(0, 255, 255, 255)), ([single]0)
        $black = New-Object Drawing.Drawing2D.LinearGradientBrush $area, ([Drawing.Color]::FromArgb(0, 0, 0, 0)), ([Drawing.Color]::Black), ([single]90)
        $g.FillRectangle($white, 0, 0, 226, 118); $g.FillRectangle($black, 0, 0, 226, 118); $white.Dispose(); $black.Dispose()
    }
    Save-Image "$work\images\hue.png" 19 118 {
        param($g)
        $b = New-Object Drawing.Drawing2D.LinearGradientBrush (New-Object Drawing.Rectangle 0, -1, 19, 120), ([Drawing.Color]::Red), ([Drawing.Color]::Red), ([single]90)
        $blend = New-Object Drawing.Drawing2D.ColorBlend 7
        $blend.Colors = [Drawing.Color[]]('#ff0000', '#ffff00', '#00ff00', '#00ffff', '#0000ff', '#ff00ff', '#ff0000' | ForEach-Object { [Drawing.ColorTranslator]::FromHtml($_) })
        $blend.Positions = [single[]](0..6 | ForEach-Object { $_ / 6 }); $b.InterpolationColors = $blend
        $g.FillRectangle($b, 0, 0, 19, 118); $b.Dispose()
    }
    Save-Image "$work\images\ring.png" 13 13 {
        param($g)
        foreach ($c in @('#1b1b1b', 3.6), @('#ffffff', 1.8)) { $pen = New-Object Drawing.Pen ([Drawing.ColorTranslator]::FromHtml($c[0])), $c[1]; $g.DrawEllipse($pen, 2, 2, 8, 8); $pen.Dispose() }
    }
    foreach ($b in @{ 'badge' = '#f2b63c'; 'badge-none' = '#4a5865' }.GetEnumerator()) {
        Save-Image "$work\images\$($b.Key).png" 28 16 {
            param($g)
            $shape = Rounded 0 0 28 16 15; $fill = New-Object Drawing.SolidBrush ([Drawing.ColorTranslator]::FromHtml($b.Value))
            $g.FillPath($fill, $shape); $shape.Dispose(); $fill.Dispose()
        }
    }


    # Test exactly what will be packaged.
    # The parts don't depend on each other, so they run at the same time.
    $parts = [ordered]@{
        rules    = "HelperTests.ps1 -Part Rules"
        store    = "HelperTests.ps1 -Part Store"
        history  = "HelperTests.ps1 -Part History"
        recorder = "HelperTests.ps1 -Part Recorder"
        press    = "HelperTests.ps1 -Part Press"
        opener   = "HelperTests.ps1 -Part Opener"
        drag     = "HelperTests.ps1 -Part Drag"
        font     = "HelperTests.ps1 -Part ClipFont"
        preview  = "HelperTests.ps1 -Part Preview"
        search   = "HelperTests.ps1 -Part Search"
        keys     = "HelperTests.ps1 -Part Hotkey,Paster"
        ready    = "HelperTests.ps1 -Part Ready"
        filter   = "HelperTests.ps1 -Part Filter"
        group    = "HelperTests.ps1 -Part Group"
        panel    = "HelperTests.ps1 -Part Panel"
        settings = "HelperTests.ps1 -Part Settings,Sizer"
        look     = "HelperTests.ps1 -Part Look"
        wall     = "HelperTests.ps1 -Part Wallpaper"
        through  = "HelperTests.ps1 -Part SeeThrough"
        window   = "SettingsPageTests.ps1 -Mode normal,never,cancel,gone,broken,real -Page '$work'$(if ($Picture) { " -Picture '$Picture'" })"
        colors   = "SettingsPageTests.ps1 -Mode colors -Page '$work'"
        fonts    = "SettingsPageTests.ps1 -Mode font,many -Page '$work'"
        backs    = "SettingsPageTests.ps1 -Mode wallpaper -Page '$work'"
        pagesize = "PageTests.ps1 -Mode size -Page '$work'$(if ($Picture) { " -Picture '$Picture'" })"
        page     = "PageTests.ps1 -Mode normal -Page '$work'$(if ($Picture) { " -Picture '$Picture'" })"
        pagelook = "PageTests.ps1 -Mode look -Page '$work'"
        pagefade = "PageTests.ps1 -Mode fade -Page '$work'"
        pagekeys = "PageTests.ps1 -Mode keys -Page '$work'"
        pagesort = "PageTests.ps1 -Mode sort -Page '$work'"
        together = "PageTests.ps1 -Mode sidebar,broken,open,real -Page '$work'"
        checkup  = "CheckPanelTests.ps1 "
    }
    $busy = @()
    $running = foreach ($p in $parts.GetEnumerator()) {
        while (@($busy | Where-Object { -not $_.Process.HasExited -and $_.Since.Elapsed.TotalMinutes -lt 3 }).Count -ge $AtOnce) { Start-Sleep -Milliseconds 100 }
        $run = "& '$PSScriptRoot\tests\$($p.Value.Split(' ')[0])' $($p.Value.Substring($p.Value.IndexOf(' '))) -Dll '$work\ClipboardPanel.dll'; exit `$LASTEXITCODE"
        $code64 = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($run))
        $made1 = Start-Process powershell.exe -ArgumentList "-NoProfile -Sta -ExecutionPolicy Bypass -OutputFormat Text -EncodedCommand $code64" -NoNewWindow -PassThru -RedirectStandardOutput "$work.$($p.Key).log" -RedirectStandardError "$work.$($p.Key).err"
        [void]$made1.Handle   # keeps the exit code readable
        $one = [pscustomobject]@{ Name = $p.Key; Process = $made1; Since = [Diagnostics.Stopwatch]::StartNew() }
        $busy += $one; $one
    }
    $bad = @()
    foreach ($r in $running) {
        if (-not $r.Process.WaitForExit([Math]::Max(0, 180000 - $r.Since.ElapsedMilliseconds))) { $r.Process.Kill(); $r.Process.WaitForExit() }
        Get-Content "$work.$($r.Name).log"
        if ($r.Process.ExitCode -ne 0) { $bad += $r.Name; Get-Content "$work.$($r.Name).err" }
    }
    if ($bad) { throw "Tests failed: $($bad -join ', ')" }
    $name = [Reflection.AssemblyName]::GetAssemblyName("$work\ClipboardPanel.dll").FullName
    if (-not [IO.File]::ReadAllText("$work\main.js").Contains("""$name""")) { throw "The page asks for a different helper than $name." }

    if ($SignWith) { New-Cab $work $made }
    else {
        $zip = [IO.Compression.ZipFile]::Open($made, 'Create')
        try {
            foreach ($f in Get-ChildItem $work -Recurse -File) {
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $f.FullName.Substring($work.Length + 1).Replace('\', '/'))
            }
        } finally { $zip.Dispose() }
    }
    if ($SignWith) { Add-Signature $made 'The gadget' }

    # Unpack it again and compare every file with what was tested. Only then does it replace the last one.
    $check = New-Item -ItemType Directory -Path "$work.check"
    if ($SignWith) { [void](& "$env:WINDIR\System32\expand.exe" $made '-F:*' $check.FullName); if ($LASTEXITCODE) { throw 'The finished gadget could not be opened.' } }
    else { [IO.Compression.ZipFile]::ExtractToDirectory($made, $check.FullName) }
    $names = Get-ChildItem $check.FullName -Recurse -File | ForEach-Object { $_.FullName.Substring($check.FullName.Length + 1).Replace('\', '/') } | Sort-Object
    $need = @('ClipboardPanel.dll', 'gadget.xml', 'main.css', 'main.html', 'main.js', 'settings.css', 'settings.html', 'settings.js') + ('icon', 'grip', 'edge', 'panel', 'pause', 'resume',
        'tab-text', 'tab-text-on', 'tab-media', 'tab-media-on', 'tab-files', 'tab-files-on', 'tab-pinned', 'tab-pinned-on',
        'clip-text', 'clip-media', 'clip-files', 'clip-web', 'clip-play', 'clip-lock', 'clip-tile', 'search', 'search-on', 'clear', 'badge', 'badge-none', 'funnel', 'funnel-on', 'open', 'closed', 'off', 'pill', 'pill-on', 'square', 'hue', 'ring' | ForEach-Object { "images/$_.png" })
    if (($names -join '|') -ne (($need | Sort-Object) -join '|')) { throw "Unexpected files in the package: $($names -join ', ')" }
    foreach ($n in $names) {
        if ((Get-FileHash "$($check.FullName)\$n").Hash -ne (Get-FileHash "$work\$n").Hash) { throw "$n in the package is not the one that was tested." }
    }

    New-Item -ItemType Directory -Path $dist -Force | Out-Null
    $out = Join-Path $dist 'ClipboardPanel.gadget'
    Move-Item $made $out -Force
    "Built $out, version $version ($((Get-Item $out).Length) bytes, $($names.Count) files$(if ($SignWith) { ', signed' }))"
}
finally {
    Remove-Item "$work*" -Recurse -Force
}
