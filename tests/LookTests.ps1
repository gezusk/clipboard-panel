'== Colors'
function Hex($c) { [ClipboardPanel.Palette]::Hex($c) }
function Style([hashtable]$Values) { [ClipboardPanel.Settings]::Read((@{ style = $Values } | ConvertTo-Json)).Style }
function Colors([hashtable]$Values = @{}) { New-Object ClipboardPanel.Palette (Style $Values) }
function Contrast([string]$A, [string]$B) { [ClipboardPanel.Palette]::Contrast([Drawing.ColorTranslator]::FromHtml($A), [Drawing.ColorTranslator]::FromHtml($B)) }
Check 'black on white' ([Math]::Round((Contrast '#000000' '#FFFFFF'), 1)) 21
Check 'a color on itself' (Contrast '#1D252D' '#1D252D') 1
Check 'white on the starting color' (Hex (Colors).Ink) '#ffffff'
Check 'black on a light one' (Hex (Colors @{ background = '#F6F1E6' }).Ink) '#000000'
Check 'the better one on mid-gray' (Hex (Colors @{ background = '#808080' }).Ink) '#000000'
Check 'and on a darker gray' (Hex (Colors @{ background = '#6A6A6A' }).Ink) '#ffffff'
Check 'words on the highlight' "$((Colors).All['#1a1300'] | ForEach-Object { Hex $_ }) $(Hex (Colors @{ highlight = '#102040' }).All['#1a1300'])" '#1a1300 #ffffff'
Check 'a color of the user''s own' (Hex (Colors @{ textColor = '#AABBCC' }).Ink) '#aabbcc'
$start = Colors; $moved = @($start.All.Keys | Where-Object { (Hex $start.All[$_]) -ne $_ })
Check 'the starting look has the colors the panel always had' ($moved -join ' ') ''
$css = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\src\page\main.css'))
Check 'every color in main.css is known' (@([regex]::Matches($css, '#[0-9a-fA-F]{6}\b') | ForEach-Object { $_.Value.ToLower() } | Sort-Object -Unique | Where-Object { -not $start.All.ContainsKey($_) }) -join ' ') ''
$light = Colors @{ background = '#F6F1E6'; highlight = '#0A7D6A' }
Check 'a light look keeps none of the dark ones' (@($start.All.Keys | Where-Object { (Hex $light.All[$_]) -eq $_ }) -join ' ') ''
$rnd = New-Object Random 7; $hard = @(); $faint = @(); $same = @()
foreach ($i in 1..200) {
    $b = '#{0:X6}' -f $rnd.Next(0x1000000); $h = '#{0:X6}' -f $rnd.Next(0x1000000); $c = Colors @{ background = $b; highlight = $h }
    foreach ($s in '#1d252d', '#12181e', '#232d37', '#2a3540', '#33414e', '#4a3c17', '#6b511a', '#26313b') {
        if ([ClipboardPanel.Palette]::Contrast($c.Ink, $c.All[$s]) -lt 4.5) { $hard += "$b/$h $s" }
        if ($s -ne '#12181e' -and [ClipboardPanel.Palette]::Contrast($c.All['#9aa8b4'], $c.All[$s]) -lt 3) { $faint += "$b/$h $s" }
    }
    if ([ClipboardPanel.Palette]::Contrast($c.All['#9aa8b4'], $c.All['#12181e']) -lt 3) { $faint += "$b/$h box" }
    if ((@('#1d252d', '#2a3540', '#33414e') | ForEach-Object { Hex $c.All[$_] } | Sort-Object -Unique).Count -ne 3) { $same += $b }
}
Check 'main text can be read on 200 made-up backgrounds' (($hard | Select-Object -First 4) -join ', ') ''
Check 'and small gray text' (($faint | Select-Object -First 4) -join ', ') ''
Check 'hovered and chosen rows can be told apart' (($same | Select-Object -First 4) -join ', ') ''

'== Pictures that follow the colors'
function PictureOf([string]$Address) { New-Object Drawing.Bitmap (New-Object IO.MemoryStream (, [Convert]::FromBase64String($Address.Substring($Address.IndexOf(',') + 1)))) }
function Colors-In($b) { $r = @{}; for ($x = 0; $x -lt $b.Width; $x++) { for ($y = 0; $y -lt $b.Height; $y++) { $q = $b.GetPixel($x, $y); if ($q.A -gt 250) { $r[(Hex $q)] = 1 + $r[(Hex $q)] } } }; $r }
$gadget = NewFolder; [void](New-Item -ItemType Directory "$gadget\images")
function Made([string]$Name, [string]$Fill, [string]$Line) { $b = New-Object Drawing.Bitmap 20, 20; $g = [Drawing.Graphics]::FromImage($b); $g.Clear([Drawing.Color]::FromArgb(3, 255, 255, 255)); if ($Fill) { $f = New-Object Drawing.SolidBrush ([Drawing.ColorTranslator]::FromHtml($Fill)); $g.FillRectangle($f, 2, 2, 16, 16) }; $f = New-Object Drawing.SolidBrush ([Drawing.ColorTranslator]::FromHtml($Line)); $g.FillRectangle($f, 5, 5, 4, 4); $g.Dispose(); $b.Save("$gadget\images\$Name.png"); $b.Dispose() }
foreach ($n in [ClipboardPanel.Painter]::Recolored) { $k = @($n.Split(' ')); if ($k.Count -eq 3) { Made $k[0] $k[1] $k[2] } else { Made $k[0] '' $k[1] } }
$noWall = New-Object ClipboardPanel.Wallpaper ''; $painter = New-Object ClipboardPanel.Painter $gadget, $noWall
Check 'the starting look uses the pictures that came with the gadget' $painter.Pictures((Colors), 30, 24).Count 0
$pics = $painter.Pictures($light, 30, 24)
$wrong = foreach ($n in [ClipboardPanel.Painter]::Recolored) { $k = @($n.Split(' ')); $b = PictureOf $pics[$k[0]]; $has = Colors-In $b; foreach ($c in $k[1..2]) { if ($c -and -not $has[(Hex $light.All[$c])]) { "$($k[0]) $c" } }; if ($b.GetPixel(0, 0).A -ne 3) { "$($k[0]) corner" }; $b.Dispose() }
Check 'each one in its new colors' ($wrong -join ', ') ''
$b = PictureOf $pics['search']; Check 'the search box' "$($b.Width)x$($b.Height) $((Colors-In $b)[(Hex $light.All['#12181e'])] -gt 15000)" '643x30 True'; $b.Dispose()
$tall = $painter.Pictures((Colors), 44, 36); $b = PictureOf $tall['search']; $c = PictureOf $tall['pill-on']; Check 'taller ones for a larger font' "$($b.Height) $($c.Height) $(Hex $c.GetPixel(135, 18))" '44 36 #f2b63c'; $b.Dispose(); $c.Dispose()
Check 'without the gadget''s folder' (New-Object ClipboardPanel.Painter "$gadget\nowhere", $noWall).Pictures($light, 30, 24).Count 0
$c = Colors @{ background = '#224466' }; $ms = Fastest { $painter.Pictures($c, 30, 24) }; Check "fast enough to follow a slider ($ms ms)" ($ms -lt 100) $true

'== The look on the panel'
function LookPanel { $x = NewPanel; $x.GadgetFolder = $gadget; $x }
function Back-Of($P) { $r = ($P.PanelSize() | ConvertFrom-Json).background; if ($r -eq 'images/panel.png') { return 'as it came' }; $b = New-Object Drawing.Bitmap "$gadget\$r"; try { Hex $b.GetPixel(140, 500) } finally { $b.Dispose() } }
function Shown($P) { $a = $P.Appearance() | ConvertFrom-Json; "$($a.usual) $($a.font) $($a.fontSize) $($a.colors.'#1d252d')" }
$f = NewFolder; $p = LookPanel; [void]$p.Start($f); $n = $p.Looks()
Check 'what it starts with' "$(Shown $p) $(Back-Of $p)" 'True Segoe UI 10 #1d252d as it came'
$r = $p.TryLook('{"style":{"background":"#F6F1E6","font":"georgia","fontSize":12}}') | ConvertFrom-Json
Check 'trying one shows it at once' "$($p.Looks() -ne $n) $(Shown $p) $(Back-Of $p)" 'True False Georgia 12 #f6f1e6 #f6f1e6'
Check 'and says what Automatic is' "$($r.text) $($r.hard)" '#000000 False'
Check 'nothing saved' (Test-Path "$f\settings.json") $false
Check 'hard to read' (($p.TryLook('{"style":{"background":"#F6F1E6","textColor":"#DDDDDD"}}') | ConvertFrom-Json).hard) $true
$n = $p.Looks(); [void]$p.TryLook('{"style":{"background":"#F6F1E6","textColor":"#DDDDDD"}}'); Check 'the same again changes nothing' ($p.Looks() -eq $n) $true
[void]$p.TrySettings('{"mostClips":50}'); Check 'nor does counting clips' ($p.Looks() -eq $n) $true
[void]$p.CancelSettings(); Check 'Cancel puts it back' "$($p.Looks() -ne $n) $(Shown $p) $(Back-Of $p)" 'True True Segoe UI 10 #1d252d as it came'
[void]$p.TryLook('{"style":{"font":"No Such Font 9"}}'); Check 'a font that is not installed' (Shown $p) 'True Segoe UI 10 #1d252d'
[void]$p.SaveSettings('{"mostClips":77,"style":{"background":"#223344","font":"Georgia","fontSize":14}}')
Check 'OK keeps it' "$(Shown $p) $(($p.ReadSettings() | ConvertFrom-Json).style.background)" 'False Georgia 14 #223344 #223344'
Check 'the starting look, for Reset' (($p.ReadSettings() | ConvertFrom-Json).usual | ForEach-Object { "$($_.background) $($_.highlight) $($_.font) $($_.fontSize) [$($_.textColor)]" }) '#1D252D #F2B63C Segoe UI 10 []'
[void]$p.TryLook('{"style":{"background":"#FFFFFF"}}'); $p.Stop(); $p = LookPanel; [void]$p.Start($f); Check 'after a restart' (Shown $p) 'False Georgia 14 #223344'
$pics = $p.Pictures(34, 28) | ConvertFrom-Json; Check 'its pictures' "$($pics.search.StartsWith('data:image/png;base64,')) $($pics.off.Length -gt 100)" 'True True'
$script:at = At 12 34; $script:down = $true; Check 'where the mouse is' $p.Mouse() '12 34 1'; $script:down = $false; Check 'and let go' $p.Mouse() '12 34 0'
$j = [IO.File]::ReadAllText("$f\settings.json"); $p.Stop(); [IO.File]::WriteAllText("$f\settings.json", $j.Replace('Georgia', 'Gone Font')); $p = LookPanel; [void]$p.Start($f); Check 'a font that was uninstalled' (Shown $p) 'False Segoe UI 14 #223344'
$t = [Diagnostics.Stopwatch]::StartNew(); $fonts = ($p.Fonts() | ConvertFrom-Json).fonts
Check 'the fonts, A to Z' ((@($fonts | ForEach-Object { $_[0] }) -join '|') -eq (@($fonts | ForEach-Object { $_[0] } | Sort-Object { $_.ToUpperInvariant() } -Culture en-US) -join '|')) $true
Check 'symbol fonts are marked' "$(@($fonts | Where-Object { $_[0] -in 'Georgia', 'Segoe UI', 'Wingdings' -and $true } | ForEach-Object { "$($_[0]) $($_[1])" }) -join ', ')" 'Georgia False, Segoe UI False, Wingdings True'
$p.Stop(); Check 'before it starts' "$(IsError $p.Appearance()) $(IsError $p.TryLook('{}'))" 'True True'
