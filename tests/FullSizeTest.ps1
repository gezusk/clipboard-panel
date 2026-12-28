# Runs a finished gadget file at full size: 2,000 made-up clips, the real page and the real helper, in a temporary folder.
# build.ps1 doesn't run it. Nothing shows on the screen, and the real clipboard and saved clips are never touched.
# -Long: instead of the timings, about a day of use squeezed into a minute, to see whether memory or anything else piles up.
# Run in Windows PowerShell 5.1:  powershell -Sta -File FullSizeTest.ps1 [-Long] [-Gadget <file>]
param([string]$Gadget = (Join-Path $PSScriptRoot '..\dist\ClipboardPanel.gadget'), [switch]$Long)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'PageHost.ps1')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('ClipboardPanelFull-' + [guid]::NewGuid().ToString('N'))
$failed = 0
function Check([string]$Name, $Actual, $Expected) { if ("$Actual" -ceq "$Expected") { "PASS  $Name" } else { "FAIL  $Name  (expected '$Expected', got '$Actual')"; $script:failed++ } }
function Under([string]$Name, [double]$Value, [double]$Most, [string]$Unit = 'ms') { if ($Value -lt $Most) { "PASS  $Name ($([Math]::Round($Value, 1)) $Unit)" } else { "FAIL  $Name  ($([Math]::Round($Value, 1)) $Unit, and it should be under $Most)"; $script:failed++ } }
Add-Type 'using System; using System.Runtime.InteropServices; public static class Used { [DllImport("user32.dll")] public static extern int GetGuiResources(IntPtr p, int k); }'
function Now-Used {
    [GC]::Collect(); [GC]::WaitForPendingFinalizers(); [GC]::Collect(); $q = [Diagnostics.Process]::GetCurrentProcess()
    [pscustomobject]@{ MB = $q.PrivateMemorySize64 / 1MB; Gdi = [Used]::GetGuiResources($q.Handle, 0); User = [Used]::GetGuiResources($q.Handle, 1); Handles = $q.HandleCount; Threads = $q.Threads.Count }
}
function Say-Used($U) { "$([int]$U.MB) MB, GDI $($U.Gdi), USER $($U.User), handles $($U.Handles), threads $($U.Threads)" }
# Lets the page and the helper work until something is so. Leaves the longest time the page was held up in $hold.
function Watch([scriptblock]$Until, [double]$Seconds = 10) {
    $script:hold = 0; $t = [Diagnostics.Stopwatch]::StartNew(); $one = New-Object Diagnostics.Stopwatch
    while (-not (& $Until) -and $t.Elapsed.TotalSeconds -lt $Seconds) { $one.Restart(); [Windows.Forms.Application]::DoEvents(); $script:hold = [Math]::Max($script:hold, $one.Elapsed.TotalMilliseconds); Start-Sleep -Milliseconds 2 }
    $t.Elapsed.TotalMilliseconds
}
function Rest([double]$Seconds) { [void](Watch { $false } $Seconds) }
function Page([string]$Code) { $web.Document.InvokeScript('eval', @($Code)) }
function Do-It([string]$What) { [void]$web.Document.InvokeScript('press', @($What)) }
function CopyIn($Data) { $script:incoming = $Data; $panel.Recorder.Changed() }
function Words([string]$Text) { , (Data @{ UnicodeText = $Text }) }
try {
    # Unpack it as the sidebar would. A signed gadget is a cab, and one that isn't is a zip.
    [void](New-Item -ItemType Directory "$tmp\g"); $Gadget = (Resolve-Path $Gadget).Path
    if ([Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($Gadget), 0, 4) -eq 'MSCF') { [void](& "$env:WINDIR\System32\expand.exe" $Gadget '-F:*' "$tmp\g") }
    else { Add-Type -AssemblyName System.IO.Compression.FileSystem; [IO.Compression.ZipFile]::ExtractToDirectory($Gadget, "$tmp\g") }
    "Version $(([xml][IO.File]::ReadAllText("$tmp\g\gadget.xml")).gadget.version)"
    [void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes("$tmp\g\ClipboardPanel.dll"))
    . (Join-Path $PSScriptRoot 'MadeUp.ps1')

    # 1,800 texts and 200 pictures, from the last 25 days. Every 50th is pinned.
    $folder = "$tmp\saved\ClipboardPanel"; $store = New-Object ClipboardPanel.Store $folder; $random = New-Object Random 5; $now = [DateTime]::UtcNow
    $some = -split 'printer room laptop meeting budget server ticket campus library network account schedule projector badge invoice roster'
    $from = 'chrome', 'EXCEL', 'WINWORD', 'notepad', 'powershell'; $made = New-Object Collections.Generic.List[object]
    foreach ($i in 0..1999) {
        if ($i % 10 -eq 9) { $b = Colored (300 + $i % 40) 200; $b.SetPixel(1, 1, [Drawing.Color]::FromArgb($i % 256, [int][Math]::Floor($i / 256), 9)); $c = ReadCopy (Data @{ Bitmap = $b }); $b.Dispose(); $clip = $c.Clip; $store.SaveClip($clip.Id, $c.Payload, $c.Thumb) }
        else {
            $text = "clip$i " + ((1..(15 + $random.Next(60)) | ForEach-Object { $some[$random.Next($some.Count)] }) -join ' ')
            $clip = NewClip $text.Substring(0, 70); $clip.Hash = "h$i"; $clip.Bytes = $text.Length * 2; $clip.Icon = '.txt'; $store.SaveClip($clip.Id, (NewPayload $text), $null)
        }
        $clip.Source = $from[$i % 5]; $clip.LastCopied = $now.AddMinutes(-18 * $i - 1); if ($i % 50 -eq 0) { $clip.PinnedAt = $now.AddMinutes(-$i) }
        $made.Add([pscustomobject]@{ Clip = $clip; Text = $text; Picture = $i % 10 -eq 9 }); $text = $null
    }
    $store.SaveList((StateOf ($made | ForEach-Object Clip))); $store.Dispose(); $store = $null
    # 1,960 clips aren't pinned, so one more than that is over the limit.
    [IO.File]::WriteAllText("$folder\settings.json", [ClipboardPanel.Settings]::Read('{"clearDays":30,"mostClips":1960,"imageMb":200}').Write())

    $best = [int]::MaxValue; if (-not $Long) { foreach ($i in 1..3) { $p = NewPanel; $t = [Diagnostics.Stopwatch]::StartNew(); [void]$p.Start($folder); $best = [Math]::Min($best, $t.Elapsed.TotalMilliseconds); $p.Stop() } }

    Copy-Item (Join-Path $PSScriptRoot 'page-test.js') "$tmp\g"
    $html = [IO.File]::ReadAllText("$tmp\g\main.html"); $tag = '<script type="text/javascript" src="main.js"></script>'
    [IO.File]::WriteAllText("$tmp\g\full.html", $html.Replace($tag, "<script>var MODE = 'real', REAL_FOLDER = $("$tmp\saved" | ConvertTo-Json);</script><script type=""text/javascript"" src=""page-test.js""></script>$tag"))
    [Dropper]::StayBack()
    $panel = NewPanel; $script:answer = 1; $panel.GadgetFolder = "$tmp\g"; $script:over = $true; $panel.MouseOver = { $script:over }
    $panel.Preview.PanelAt = { param($q) New-Object Drawing.Rectangle -20000, -20000, 280, 1000 }; $panel.Preview.ScreenAt = { param($q) New-Object Drawing.Rectangle -20000, -20000, 1920, 1040 }
    $web = New-Object Windows.Forms.WebBrowser; $web.ScriptErrorsSuppressed = $true; $web.ScrollBarsEnabled = $false; $web.Width = 280; $web.Height = 1000; $web.ObjectForScripting = $panel
    $form = New-Object Windows.Forms.Form; $form.Controls.Add($web); [void]$web.Handle   # never shown
    $web.Navigate("$tmp\g\full.html")
    $ms = Watch { $web.ReadyState -eq 'Complete' -and (Page 'rows().length') -gt 0 } 20

    if (-not $Long) {
        '== 2,000 clips: opening, scrolling and searching'
        # Once, when the sidebar starts. With 20 clips it's about 300 ms, for loading the page and the helper.
        Under 'the page opens and shows its clips' $ms 3000; "      holding up the sidebar for $([int]$hold) ms"
        Under 'starting the helper, the best of three' $best 300
        $ms = Watch { -not (View $panel).reading } 30; Under 'every clip can be searched' ($ms / 1000) 15 's'; Under 'and reading them holds up the page for' $hold 100
        $script:inFront = [Dropper]::Outermost($web.Handle)
        foreach ($word in 'p', 'pr', 'pri', 'prin', 'print', 'printer', 'clip1234') {
            $want = @($made | Where-Object { -not $_.Picture -and -not $_.Clip.PinnedAt -and $_.Text.Contains($word) }).Count
            $before = $panel.Version(); Do-It "type $word"; $ms = Watch { $panel.Version() -ne $before -and (Page 'words(within(tab("text"), "badge")[0])') -eq "$want" } 5
            Under "typing '$word' shows its $want matches, after the pause for typing," ($ms - 150) 250; Under "  holding up the page for" $hold 150
        }
        Do-It 'type '; [void](Page 'el("q").value = ""'); Rest 0.6
        # The page draws 60 rows more each time the end of the list comes near.
        $most = 0; $all = @($made | Where-Object { -not $_.Picture -and -not $_.Clip.PinnedAt }).Count
        while ((Page 'rows().length') -lt $all) { $n = Page 'rows().length'; $one = [Diagnostics.Stopwatch]::StartNew(); [void](Page 'el("list").scrollTop = 999999'); $now = $one.Elapsed.TotalMilliseconds; [void](Watch { (Page 'rows().length') -gt $n } 5); $most = [Math]::Max($most, [Math]::Max($now, $hold)); if ((Page 'rows().length') -eq $n) { break } }
        Check 'scrolling to the end shows every clip once' "$(Page 'rows().length') $(@("$(Page 'titles()')".Split(',') | Sort-Object -Unique).Count)" "$all $all"
        Under 'the slowest step on the way holds up the page for' $most 400
        '== 2,000 clips: a new copy'
        $last = ($made | Where-Object { -not $_.Clip.PinnedAt } | Select-Object -Last 1).Clip.Id
        CopyIn (Words 'brand new words'); $ms = Watch { (Page 'title(rows()[0])') -eq 'brand new words' } 5; "      with the whole list drawn: there in $([int]$ms) ms, holding up the page for $([int]$hold) ms"; Under 'a copy with the whole list on the page holds it up for' $hold 400
        Do-It 'tab media'; Rest 0.3; Do-It 'tab text'; Rest 0.5
        CopyIn (Words 'more new words'); $ms = Watch { (Page 'title(rows()[0])') -eq 'more new words' } 5; Under 'and as it is usually, for' $hold 60
        Watch { -not (Test-Path "$folder\clips\$last.dat") } 5 | Out-Null
        $counts = (View $panel).tabs; Check 'the oldest makes room, and the pinned ones stay' "$($counts.text.count + $counts.media.count + $counts.files.count) $($counts.pinned.count) $(Test-Path "$folder\clips\$last.dat")" '1960 40 False'
        '== 2,000 clips: filters'
        $local = [DateTime]::Now; $left = $made | Where-Object { $_.Clip.Id -ne $last }
        function Total { $c = (View $panel).tabs; $c.text.count + $c.media.count + $c.files.count + $c.pinned.count }
        [void]$panel.Filter('date', 'Last 7 days', $true); $edge = $local.Date.AddDays(-6); Check 'the last 7 days' (Total) (2 + @($left | Where-Object { $_.Clip.LastCopied.ToLocalTime() -ge $edge }).Count)
        [void]$panel.Filter('type', 'Pictures', $true); Check 'and pictures' (Total) (@($left | Where-Object { $_.Picture -and $_.Clip.LastCopied.ToLocalTime() -ge $edge }).Count)
        [void]$panel.Filter('date', '', $false); [void]$panel.Filter('type', '', $false); [void]$panel.Filter('from', 'Excel', $true); Check 'one program' (Total) (@($left | Where-Object { $_.Clip.Source -eq 'EXCEL' }).Count)
        [void]$panel.Search('printer'); Check 'and a word' (Total) (@($left | Where-Object { $_.Clip.Source -eq 'EXCEL' -and "$($_.Text)".Contains('printer') }).Count); [void]$panel.Search(''); [void]$panel.Filter('from', '', $false)
        '== 2,000 clips: the limit for pictures'
        $kb = ((View $panel 'media' 0 200).rows).Count; $texts = (View $panel).tabs.text.count; $size = ($made | Where-Object Picture | ForEach-Object { $_.Clip.ImageBytes } | Measure-Object -Sum).Sum
        Check 'made-up pictures are too small to reach it' ($size -lt 10MB) $true
        $state = New-Object ClipboardPanel.State; foreach ($m in $made) { $c = $m.Clip.Copy(); if ($m.Picture) { $c.ImageBytes = 1MB }; $state.Clips.Add($c) }
        $h = New-Object ClipboardPanel.History $state; $s = [ClipboardPanel.Settings]::Read('{"clearDays":0,"mostClips":2000,"imageMb":50}'); $gone = $h.Tidy([DateTime]::UtcNow, $s, $true)
        Check 'if they were 1 MB each, the newest 50 stay, and every text' "$($h.In('media').Count) $($h.In('text').Count) $($gone.Count)" '50 1760 150'
    }
    else {
        '== A long run'
        $n = 0
        function Use([double]$Seconds) {
            $t = [Diagnostics.Stopwatch]::StartNew()
            while ($t.Elapsed.TotalSeconds -lt $Seconds) {
                $script:n++; $k = $script:n
                if ($k % 5) { CopyIn (Words "long run $k $($some[$k % 16])") } else { $b = Colored (200 + $k % 90) 120; CopyIn (Data @{ Bitmap = $b }) }; Rest 0.12; if (-not ($k % 5)) { $b.Dispose() }
                Do-It "tab $(('text', 'media', 'files', 'pinned')[$k % 4])"; $script:over = [bool]($k % 2); Rest 0.08
                if ($k % 3 -eq 0) { [void]$panel.Search($some[$k % 16]); Rest 0.05; [void]$panel.Search('') }
                if ($k % 4 -eq 0) { [void]$panel.TryLook("{""style"":{""clear"":$(30 + $k % 50),""wallpaper"":""$(('none', 'dusk', 'waves', 'wood')[$k % 3])""}}"); Rest 0.15 }
                if ($k % 12 -eq 0) { [void]$panel.CancelSettings() }
                if ($k % 6 -eq 0) { $row = (View $panel 'media').rows[0]; if ($row) { [void]$panel.Hover($row.id); $panel.ClockShift = $panel.ClockShift + [TimeSpan]::FromSeconds(1); Rest 0.1; [void]$panel.Hover('') } }
                $panel.ClockShift = $panel.ClockShift + [TimeSpan]::FromSeconds(20)
            }
        }
        [void](Watch { -not (View $panel).reading } 30); Use 15; $first = Now-Used; "      after a warm-up of $n rounds: $(Say-Used $first)"; $warm = $n
        Use 15; $half = Now-Used; "      after $($n - $warm) more: $(Say-Used $half)"; Use 15; $last = Now-Used; "      after $($n - $warm): $(Say-Used $last)"
        Under 'memory grows by' ($last.MB - $first.MB) 20 'MB'
        foreach ($what in 'Gdi', 'User', 'Handles', 'Threads') { Under "$what grows by" ($last.$what - $first.$what) $(if ($what -eq 'Handles') { 60 } else { 15 }) 'more' }
        [void]$panel.CancelSettings(); $script:over = $true; Rest 0.3; $panel.ClockShift = $panel.ClockShift + [TimeSpan]::FromSeconds(5); Rest 0.5
        Check 'no see-through pictures are left' (@(Get-ChildItem "$tmp\g\look\see-*" -ErrorAction SilentlyContinue).Count) 0
    }
    [void]$web.Document.InvokeScript('closePage'); Check 'closing lets go of the saved clips' (Test-Path "$folder\panel.lock") $false
    if ($Long) {
        $web.Dispose(); $form.Dispose(); $web = $null
        foreach ($i in 1..5) { $p = NewPanel; $p.GadgetFolder = "$tmp\g"; [void]$p.Start($folder); $p.Stop() }; $first = Now-Used
        $bad = 0; foreach ($i in 1..50) { $p = NewPanel; $p.GadgetFolder = "$tmp\g"; if ($p.Start($folder) -ne '{}') { $bad++ }; [void]$p.View('text', 0, 60); $p.Stop() }; $last = Now-Used
        "      50 starts and stops: from $(Say-Used $first) to $(Say-Used $last)"
        Check 'every one of 50 starts works' $bad 0; Under 'and memory grows by' ($last.MB - $first.MB) 20 'MB'; Under 'handles grow by' ($last.Handles - $first.Handles) 60 'more'; Under 'threads grow by' ($last.Threads - $first.Threads) 10 'more'
    }
}
catch { "FAIL  stopped by an error: $_ $($_.InvocationInfo.PositionMessage)"; $failed++; if ($panel) { $panel.Stop() } }
finally { if ($store) { $store.Dispose() }; if ($web) { $web.Dispose(); $form.Dispose() }; Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
if ($failed) { "$failed failed"; exit 1 }
'Everything passed at full size'
