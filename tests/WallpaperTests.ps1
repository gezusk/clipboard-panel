'== Wallpaper'
function Wall-Style([hashtable]$Values) { [ClipboardPanel.Settings]::Read((@{ style = $Values } | ConvertTo-Json)).Style }
function Size($W, $H) { New-Object Drawing.Size $W, $H }
function At-Pixel($B, $X, $Y) { [ClipboardPanel.Palette]::Hex($B.GetPixel($X, $Y)) }
function Near([string]$A, [string]$B, [int]$Most = 3) { $x = [Drawing.ColorTranslator]::FromHtml($A); $y = [Drawing.ColorTranslator]::FromHtml($B); [Math]::Max([Math]::Abs($x.R - $y.R), [Math]::Max([Math]::Abs($x.G - $y.G), [Math]::Abs($x.B - $y.B))) -le $Most }
# 400 by 200: red on the left, blue on the right, and a green square of 40 in the middle.
function Made-Picture([string]$File, $W = 400, $H = 200, [string]$Kind = 'Png', [scriptblock]$Then) {
    $b = New-Object Drawing.Bitmap $W, $H; $g = [Drawing.Graphics]::FromImage($b)
    $g.FillRectangle([Drawing.Brushes]::Red, 0, 0, $W / 2, $H); $g.FillRectangle([Drawing.Brushes]::Blue, $W / 2, 0, $W / 2, $H); $s = $H / 5; $g.FillRectangle([Drawing.Brushes]::Lime, ($W - $s) / 2, ($H - $s) / 2, $s, $s); $g.Dispose()
    if ($Then) { & $Then $b }
    $b.Save($File, [Drawing.Imaging.ImageFormat]::$Kind); $b.Dispose()
}
function Run-Of($B, [string]$Hex, [int]$Line, [bool]$Down) { $n = 0; $most = if ($Down) { $B.Height } else { $B.Width }; for ($i = 0; $i -lt $most; $i++) { $c = if ($Down) { At-Pixel $B $Line $i } else { At-Pixel $B $i $Line }; if (Near $c $Hex 60) { $n++ } }; $n }
$own = NewFolder; [void](New-Item -ItemType Directory $own); $from = NewFolder; [void](New-Item -ItemType Directory $from)
Made-Picture "$from\a.png"
$w = New-Object ClipboardPanel.Wallpaper $own
Check 'no own picture yet' "$($w.HasOwn) $($null -eq $w.Get('own')) $($null -eq $w.Get(''))" 'False True True'
Check 'a picture is taken' "$($w.Take("$from\a.png")) $($w.HasOwn)" 'True True'
Check 'but not saved before OK' @(Get-ChildItem $own).Count 0
$s = Wall-Style @{ wallpaper = 'own'; fit = 'fill'; dim = 0; background = '#102030' }
$b = $w.Scene($s, (Size 200 400)); Check 'Fill covers all of it' "$(At-Pixel $b 1 1) $(At-Pixel $b 198 398)" '#ff0000 #0000ff'
Check 'and keeps its shape' "$([Math]::Abs((Run-Of $b '#00ff00' 200 $false) - 80) -le 2) $([Math]::Abs((Run-Of $b '#00ff00' 100 $true) - 80) -le 2)" 'True True'
$s.Fit = 'fit'; $b = $w.Scene($s, (Size 200 400)); Check 'Fit shows all of it, on the background color' "$(At-Pixel $b 100 20) $(At-Pixel $b 3 200) $(At-Pixel $b 196 200) $(At-Pixel $b 100 380)" '#102030 #ff0000 #0000ff #102030'
Check 'and keeps its shape too' "$([Math]::Abs((Run-Of $b '#00ff00' 200 $false) - 20) -le 2) $([Math]::Abs((Run-Of $b '#00ff00' 100 $true) - 20) -le 2)" 'True True'
Made-Picture "$from\small.png" 40 20; [void]$w.Take("$from\small.png")
$s.Fit = 'tile'; $b = $w.Scene($s, (Size 200 400)); Check 'Tile repeats it' "$(At-Pixel $b 5 5) $(At-Pixel $b 35 5) $(At-Pixel $b 45 25) $(At-Pixel $b 195 395)" '#ff0000 #0000ff #ff0000 #0000ff'

'== The user''s own picture'
Made-Picture "$from\big.jpg" 3000 1000 Jpeg; [void]$w.Take("$from\big.jpg"); $b = $w.Get('own'); Check 'a big one is made smaller' "$($b.Width)x$($b.Height)" '1400x467'
Made-Picture "$from\tall.jpg" 1000 3000 Jpeg; [void]$w.Take("$from\tall.jpg"); $b = $w.Get('own'); Check 'a tall one too' "$($b.Width)x$($b.Height)" '480x1440'
Made-Picture "$from\turned.jpg" 600 300 Jpeg {
    param($b)
    foreach ($tag in @(0x0112, 3, [byte[]](6, 0)), @(0x010F, 2, [Text.Encoding]::ASCII.GetBytes("MadeUpCamera`0"))) {
        $i = [Runtime.Serialization.FormatterServices]::GetUninitializedObject([Drawing.Imaging.PropertyItem]); $i.Id = $tag[0]; $i.Type = $tag[1]; $i.Value = $tag[2]; $i.Len = $tag[2].Length; $b.SetPropertyItem($i)
    }
}
Check 'the made-up photo names its camera' ([Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes("$from\turned.jpg")).Contains('MadeUpCamera')) $true
[void]$w.Take("$from\turned.jpg"); $b = $w.Get('own'); Check 'a sideways photo is turned' "$($b.Width)x$($b.Height) $(Near (At-Pixel $b 150 20) '#ff0000' 12) $(Near (At-Pixel $b 150 580) '#0000ff' 12)" '300x600 True True'
[void]$w.Keep(); Check 'OK saves it' ((Get-ChildItem $own).Name -join ' ') 'wallpaper.png'
$saved = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes("$own\wallpaper.png")); Check 'without the hidden details' "$($saved.Contains('MadeUpCamera')) $($saved.Contains('eXIf'))" 'False False'
Remove-Item "$from\turned.jpg"; $w = New-Object ClipboardPanel.Wallpaper $own; $b = $w.Get('own'); Check 'the original can go' "$($b.Width)x$($b.Height)" '300x600'
$mark = $w.Mark('own'); [void]$w.Take("$from\a.png"); Check 'another one has another name' ($w.Mark('own') -ne $mark) $true
[void]$w.Forget(); Check 'Cancel leaves the old one' "$($w.Mark('own') -eq $mark) $($w.Get('own').Width)" 'True 300'
[void]$w.Take("$from\a.png"); $old = $w.Keep(); Check 'OK replaces it' "$($w.Get('own').Width) $((New-Object ClipboardPanel.Wallpaper $own).Get('own').Width)" '400 400'
$w.PutBack($old); Check 'and it can be put back' "$($w.Get('own').Width) $((New-Object ClipboardPanel.Wallpaper $own).Get('own').Width)" '300 300'
Made-Picture "$from\b.bmp" 50 50 Bmp; Check 'a BMP' $w.Take("$from\b.bmp") $true; [void]$w.Forget()

'== Pictures that can''t be used'
[IO.File]::WriteAllText("$from\words.jpg", 'These are only words.'); Check 'a text file with another name' $w.Take("$from\words.jpg") $false
$k = [IO.File]::ReadAllBytes("$from\a.png"); for ($i = 60; $i -lt $k.Length - 20; $i++) { $k[$i] = 0 }; [IO.File]::WriteAllBytes("$from\broken.png", $k); Check 'a damaged one' $w.Take("$from\broken.png") $false
Made-Picture "$from\moving.gif" 50 50 Gif; Copy-Item "$from\moving.gif" "$from\moving.png"; Check 'another kind of picture' $w.Take("$from\moving.png") $false
$f = [IO.File]::Create("$from\huge.bmp"); $f.SetLength(51MB); $f.Close(); Check 'over 50 MB' $w.Take("$from\huge.bmp") $false
$b = New-Object Drawing.Bitmap 20000, 6000, ([Drawing.Imaging.PixelFormat]::Format1bppIndexed); $b.Save("$from\wide.png", [Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
$t = [Diagnostics.Stopwatch]::StartNew(); Check 'more than 100 million pixels' $w.Take("$from\wide.png") $false; Check 'found out without opening all of it' ($t.ElapsedMilliseconds -lt 500) $true
Check 'one that is gone' $w.Take("$from\nowhere.png") $false
Check 'the old one stays through all that' "$($w.Mark('own') -eq $mark) $($w.Get('own').Width)" 'True 300'
[IO.File]::WriteAllText("$own\wallpaper.png", 'broken'); $x = New-Object ClipboardPanel.Wallpaper $own; Check 'a damaged saved one counts as none' "$($x.HasOwn) $($null -eq $x.Get('own'))" 'False True'

'== The three that come with it'
foreach ($n in 'dusk', 'waves', 'wood') { $b = $w.Get($n); Check "$n is as tall as a panel" "$($b.Width -ge 700) $($b.Height -ge 1400) $($b.GetPixel(5, 5).A)" 'True True 255' }
$tiles = $w.Tiles(); Check 'small ones for the settings window' (($tiles.Keys | Sort-Object) -join ' ') 'dusk own waves wood'
$bits = @($tiles.Values | ForEach-Object { New-Object Drawing.Bitmap (New-Object IO.MemoryStream (, [Convert]::FromBase64String($_.Substring($_.IndexOf(',') + 1)))) }); Check 'all the same size' (@($bits | ForEach-Object { "$($_.Width)x$($_.Height)" } | Sort-Object -Unique) -join ' ') '84x46'
Check 'none for a picture never chosen' $x.Tiles().ContainsKey('own') $false

'== Dim, and the colors that follow'
$w = New-Object ClipboardPanel.Wallpaper (NewFolder); $b = New-Object Drawing.Bitmap 60, 60; $g = [Drawing.Graphics]::FromImage($b); $g.Clear([Drawing.Color]::FromArgb(240, 230, 210)); $g.Dispose(); $b.Save("$from\pale.png"); $b.Dispose(); [void]$w.Take("$from\pale.png")
function Behind($Dim, $Values = @{}) { $v = @{ wallpaper = 'own'; dim = $Dim; background = '#000000' }; foreach ($k in $Values.Keys) { $v[$k] = $Values[$k] }; $w.Average((Wall-Style $v), (Size 280 1000)) }
Check 'the average with no dimming' ([ClipboardPanel.Palette]::Hex((Behind 0))) '#f0e6d2'
Check 'half dimmed' (Near ([ClipboardPanel.Palette]::Hex((Behind 50))) '#787369' 1) $true
Check 'all dimmed' ([ClipboardPanel.Palette]::Hex((Behind 100))) '#000000'
Check 'no wallpaper' ([ClipboardPanel.Palette]::Hex((Behind 0 @{ wallpaper = '' }))) '#000000'
Made-Picture "$from\flat.png" 280 100; [void]$w.Take("$from\flat.png"); Check 'Fit counts the color around it' (Near ([ClipboardPanel.Palette]::Hex((Behind 0 @{ fit = 'fit' }))) '#0d010d' 3) $true
$gadget = NewFolder; [void](New-Item -ItemType Directory $gadget); $painter = New-Object ClipboardPanel.Painter $gadget, $w
function Back($Values, $W = 280, $H = 1000) { $r = $painter.Background((Wall-Style $Values), (Size $W $H)); if ($r -eq 'images/panel.png') { return $null }; $b = New-Object Drawing.Bitmap (New-Object IO.MemoryStream (, [IO.File]::ReadAllBytes("$gadget\$r"))); $b }
[void]$w.Take("$from\pale.png")
$b = Back @{ wallpaper = 'own'; dim = 0 }; Check 'Dim 0% is the picture' "$(At-Pixel $b 140 500) $($b.GetPixel(0, 0).A -lt 60) $($b.GetPixel(140, 500).A)" '#f0e6d2 True 255'
$b = Back @{ wallpaper = 'own'; dim = 100 }; Check 'Dim 100% is the background color' ($null -eq $b) $true
$b = Back @{ wallpaper = 'own'; dim = 50; background = '#000000' }; Check 'Dim 50% is halfway' (Near (At-Pixel $b 140 500) '#787369' 1) $true
[void](Back @{}); $one = $painter.Background((Wall-Style @{ wallpaper = 'own'; dim = 50 }), (Size 280 1000)); [void]$w.Take("$from\a.png"); $two = $painter.Background((Wall-Style @{ wallpaper = 'own'; dim = 50 }), (Size 280 1000)); $three = $painter.Background((Wall-Style @{ wallpaper = 'own'; dim = 50; fit = 'tile' }), (Size 280 1000)); $four = $painter.Background((Wall-Style @{ wallpaper = 'dusk'; dim = 50 }), (Size 280 1000)); $five = $painter.Background((Wall-Style @{ wallpaper = 'dusk'; dim = 55 }), (Size 280 1000))
Check 'each has a name of its own, so an old one is never shown' (@($one, $two, $three, $four, $five | Sort-Object -Unique).Count) 5
Check 'and old ones are cleared away' (@(Get-ChildItem "$gadget\look").Count -le 2) $true
[void]$w.Forget(); Check 'a picture that is gone leaves the background color' ($null -eq (Back @{ wallpaper = 'own'; dim = 0 })) $true
$script:d = 5; $ms = Fastest { $script:d += 5; $painter.Background((Wall-Style @{ wallpaper = 'dusk'; dim = $script:d }), (Size 280 1000)) }; Check "Dim can follow its slider ($ms ms)" ($ms -lt 100) $true

'== Wallpaper on the panel'
function WallPanel { $x = NewPanel; $x.GadgetFolder = $gadget; $x.PickFile = [Func[string]] { $script:chosenFile }; $x }

function Pick($P, [string]$File) { $script:chosenFile = $File; $n = ($P.PickedWallpaper() | ConvertFrom-Json).number; [void]$P.PickWallpaper(); Pump { ($P.PickedWallpaper() | ConvertFrom-Json).number -ne $n }; $P.PickedWallpaper() | ConvertFrom-Json }
function Text-Of($P) { $a = $P.Appearance() | ConvertFrom-Json; "$($a.usual) $($a.colors.'#ffffff')" }
$f = NewFolder; $p = WallPanel; [void]$p.Start($f)
$r = $p.TryLook('{"style":{"wallpaper":"dusk","dim":60}}') | ConvertFrom-Json; Check 'Dusk at 60% keeps white text, as in the mockup' "$($r.text) $($r.hard) $(Text-Of $p)" '#ffffff False False #ffffff'
$r = Pick $p "$from\pale.png"; Check 'an own picture' "$($r.taken) [$($r.message)] $($p.Wallpapers().Contains('"own":"data:'))" 'True [] True'
$n = $p.Looks(); $r = $p.TryLook('{"style":{"wallpaper":"own","dim":10}}') | ConvertFrom-Json; Check 'text turns black on a pale one' "$($p.Looks() -ne $n) $($r.text) $(Text-Of $p)" 'True #000000 False #000000'
$r = Pick $p "$from\words.jpg"; Check 'a bad one' "$($r.taken) $($r.message)" 'False This picture can''t be used'
Check 'and the one before it stays' (Text-Of $p) 'False #000000'
$r = Pick $p ''; Check 'nothing picked' "$($r.taken) [$($r.message)]" 'False []'
$n = $p.Looks(); [void]$p.CancelSettings(); Check 'Cancel forgets the picture' "$($p.Looks() -ne $n) $(Text-Of $p) $($p.Wallpapers().Contains('"own"')) $(Test-Path "$f\wallpaper.png")" 'True True #ffffff False False'
[void](Pick $p "$from\pale.png"); [void]$p.TryLook('{"style":{"wallpaper":"own","dim":10}}'); [void]$p.SaveSettings('{"style":{"wallpaper":"own","dim":10}}'); Check 'OK keeps it' "$(Text-Of $p) $(Test-Path "$f\wallpaper.png")" 'False #000000 True'
$n = $p.Looks(); [void](Pick $p "$from\a.png"); Check 'a new one shows at once' ($p.Looks() -ne $n) $true
[void]$p.CancelSettings(); $p.Stop(); $p = WallPanel; [void]$p.Start($f); Check 'after a restart' (Text-Of $p) 'False #000000'
[void](Pick $p "$from\a.png"); [void]$p.SaveSettings('{"style":{"wallpaper":"dusk"}}'); $b = New-Object Drawing.Bitmap (New-Object IO.MemoryStream (, [IO.File]::ReadAllBytes("$f\wallpaper.png"))); Check 'one tried and did not keep' $b.Width 60; $b.Dispose()
$p.Stop(); Remove-Item "$f\wallpaper.png"; [IO.File]::WriteAllText("$f\settings.json", [IO.File]::ReadAllText("$f\settings.json").Replace('"dusk"', '"own"')); $p = WallPanel; [void]$p.Start($f); Check 'a picture that went missing' "$(Text-Of $p) $(($p.PanelSize() | ConvertFrom-Json).background)" 'True #ffffff images/panel.png'
$p.Stop(); Check 'before it starts' "$(IsError $p.Wallpapers()) $(IsError $p.PickWallpaper())" 'True True'
