'== Settings'
function Three($s) { "$($s.ClearDays) $($s.MostClips) $($s.ImageMb)" }
$start = New-Object ClipboardPanel.Settings
Check 'what it starts with' "$(Three $start) $($start.ShortcutOn) $($start.Shortcut) $($start.Width) $($start.Height)" '30 500 200 True Ctrl + ` 280 1000'
$l = $start.Style; Check 'and its look' "$($l.Background) $($l.Highlight) $($l.Font) $($l.FontSize) [$($l.TextColor)] [$($l.Wallpaper)] $($l.Fit) $($l.Dim) $($l.Clear) $($l.SolidOnHover)" '#1D252D #F2B63C Segoe UI 10 [] [] fill 60 0 True'
$s = [ClipboardPanel.Settings]::Read('{"clearDays":0,"mostClips":2000,"imageMb":10,"shortcutOn":false,"shortcut":"Ctrl + Shift + K","width":700,"height":300,"style":{"background":"#F6F1E6","highlight":"#0a7d6a","font":"Georgia","fontSize":12,"textColor":"#112233","wallpaper":"dusk","fit":"tile","dim":25,"clear":50,"solidOnHover":false}}')
$back = [ClipboardPanel.Settings]::Read($s.Write())
Check 'reads back the same' $back.Write() $s.Write()
Check 'with every value' "$(Three $back) $($back.ShortcutOn) $($back.Shortcut) $($back.Width) $($back.Height) $($back.Style.Background) $($back.Style.Highlight) $($back.Style.Font) $($back.Style.FontSize) $($back.Style.TextColor) $($back.Style.Wallpaper) $($back.Style.Fit) $($back.Style.Dim) $($back.Style.Clear) $($back.Style.SolidOnHover)" '0 2000 10 False Ctrl + Shift + K 700 300 #F6F1E6 #0A7D6A Georgia 12 #112233 dusk tile 25 50 False'
Check 'a missing value starts as usual' (Three ([ClipboardPanel.Settings]::Read('{"mostClips":50}'))) '30 50 200'
Check 'or stays as it was' (Three ([ClipboardPanel.Settings]::Read('{"mostClips":50}', $s))) '0 50 10'
$limits = [ordered]@{ clearDays = @('ClearDays', 0, 365, 30); mostClips = @('MostClips', 10, 2000, 500); imageMb = @('ImageMb', 10, 2000, 200); width = @('Width', 220, 700, 280); height = @('Height', 300, 20000, 1000) }
foreach ($k in $limits.Keys) {
    $name, $least, $most, $usual = $limits[$k]
    $got = foreach ($v in '0', '-5', '99999', '"abc"', '1e300', 'null', '[1]', '12.5') { [ClipboardPanel.Settings]::Read("{""$k"":$v}").$name }
    Check "$k stays inside its limits" @($got | Where-Object { $_ -lt $least -or $_ -gt $most }).Count 0
    Check "$k that isn't a number" "$($got[3]) $($got[5]) $($got[6])" "$usual $usual $usual"
}
Check 'days below 1 never means Never by accident' ([ClipboardPanel.Settings]::Read('{"clearDays":-5}').ClearDays) 1
foreach ($c in 'red', '#12345', '#F2B63C;x', '#GG0000', '', "#123456`n") { Check "not a color: $c" ([ClipboardPanel.Settings]::Read((@{ style = @{ background = $c } } | ConvertTo-Json)).Style.Background) '#1D252D' }
Check 'not a shortcut' ([ClipboardPanel.Settings]::Read('{"shortcut":"Ctrl + C"}').Shortcut) 'Ctrl + `'
Check 'a look it does not know' ([ClipboardPanel.Settings]::Read('{"style":{"wallpaper":"..\\x","fit":"zoom"}}').Style | ForEach-Object { "[$($_.Wallpaper)] $($_.Fit)" }) '[] fill'
Check 'not settings at all' (Throws { [ClipboardPanel.Settings]::Read('nonsense') }) 'InvalidDataException'

'== The settings file'
function NewFile($Folder) { New-Object ClipboardPanel.SettingsFile $Folder }
function Has($Folder, [string]$Name, [string]$Text) { [IO.File]::WriteAllText("$Folder\$Name", $Text) }
$never = [ClipboardPanel.Settings]::Read('{"clearDays":0}'); $ten = [ClipboardPanel.Settings]::Read('{"clearDays":10}')
$f = NewFolder; $file = NewFile $f
Check 'no file yet' "$(Three $file.Load()) $($file.Trusted)" '30 500 200 True'
$file.Save($never); $file = NewFile $f
Check 'saved' "$(Three $file.Load()) $($file.Trusted)" '0 500 200 True'
Check 'only the one file, and a note of nothing else' ((Get-ChildItem $f).Name -join ',') 'settings.json'
$file.Save($ten); Has $f 'settings.json' '{"clearDays":3'; $file = NewFile $f
Check 'cut short: the copy before it' "$(Three $file.Load()) $($file.Trusted)" '0 500 200 True'
$file.Save($ten); $file = NewFile $f; Check 'and saving works again' (Three $file.Load()) '10 500 200'
Has $f 'settings.json' ''; $file = NewFile $f; Check 'the damaged one never becomes the copy' (Three $file.Load()) '0 500 200'
$nonsense = [ordered]@{ empty = ''; 'cut short' = '{"clearDays":3'; 'something else' = '<html>'; 'a list' = '[1,2]'; 'nothing in it' = '{}'; 'no days' = '{"version":1,"mostClips":500,"imageMb":200}'; 'days in words' = '{"version":1,"clearDays":"abc","mostClips":500,"imageMb":200}'
    'days below zero' = '{"version":1,"clearDays":-1,"mostClips":500,"imageMb":200}'; 'no room for clips' = '{"version":1,"clearDays":0,"mostClips":0,"imageMb":200}'; 'no room for images' = '{"version":1,"clearDays":0,"mostClips":500,"imageMb":1}' }
foreach ($n in $nonsense.Keys) {
    $f = NewFolder; [void](New-Item -ItemType Directory $f); Has $f 'settings.json' $nonsense[$n]; Has $f 'settings.bak' $nonsense[$n]; $file = NewFile $f
    Check "both damaged, ${n}: not trusted" "$(Three $file.Load()) $($file.Trusted)" '30 500 200 False'
}
$file.Save($never); Check 'saving makes it trusted' $file.Trusted $true
$file = NewFile $f; Check 'and it stays so' "$(Three $file.Load()) $($file.Trusted)" '0 500 200 True'
$f = NewFolder; $file = NewFile $f; $file.Save($never)
$lock = [IO.File]::Open("$f\settings.json", 'Open', 'Read', 'None')
$other = NewFile $f; Check 'locked by another program: not trusted' "$(Three $other.Load()) $($other.Trusted)" '30 500 200 False'
Check 'a save that fails says so' (Throws { $file.Save($ten) }) 'IOException'
$lock.Close(); $file = NewFile $f; Check 'and leaves the old one whole' "$(Three $file.Load()) $($file.Trusted)" '0 500 200 True'

'== What the settings window calls'
function Now-Set($P) { $r = $P.ReadSettings() | ConvertFrom-Json; "$($r.clearDays) $($r.mostClips) $($r.imageMb)" }
$f = NewFolder; $p = NewPanel; [void]$p.Start($f)
1..14 | ForEach-Object { SendText $p "made-up words $_" }
$id = (View $p).rows[13].id; [void]$p.Pin($id, $true); [void]$p.Pin((View $p).rows[0].id, $false)
[void]$p.Search('secret search'); [void]$p.Search('')
Check 'what is set' (Now-Set $p) '30 500 200'
$r = $p.TrySettings('{"clearDays":30,"mostClips":10,"imageMb":200}') | ConvertFrom-Json
Check 'how many would go' $r.clears 3
Check 'trying clears nothing' "$((View $p).total) $(Now-Set $p) $(Test-Path "$f\settings.json")" '13 30 500 200 False'
[void]$p.TrySettings('{"mostClips":10}'); [void]$p.CancelSettings(); Check 'Cancel' "$((View $p).total) $(Now-Set $p)" '13 30 500 200'
$p.Stop(); Check 'closing with the window open saves nothing' (Test-Path "$f\settings.json") $false
$p = NewPanel; [void]$p.Start($f); Check 'and nothing is lost' "$((View $p).total) $(Now-Set $p)" '13 30 500 200'
Check 'OK' $p.SaveSettings('{"clearDays":0,"mostClips":10,"imageMb":50}') '{}'
Check 'clears and keeps the rest' "$((View $p).total) $((View $p 'pinned').total) $(Now-Set $p)" '10 1 0 10 50'
$p.ClockShift = [TimeSpan]::FromDays(1000); $p.Tick(); Check 'Never, years later' (View $p).total 10; $p.ClockShift = [TimeSpan]::Zero
SendText $p 'one more'; Check 'the oldest goes when it is full' (View $p).total 10
$lock = [IO.File]::Open("$f\settings.json", 'Open', 'Read', 'None')
Check 'OK when it cannot be saved' (IsError $p.SaveSettings('{"clearDays":1,"mostClips":10}')) $true; $lock.Close()
Check 'says so and changes nothing' "$((View $p).notice) $(Now-Set $p)" "The settings couldn't be saved, so nothing was changed 0 10 50"
Check 'nonsense from the page' (IsError $p.SaveSettings('nonsense')) $true
Check 'and trying it' (IsError $p.TrySettings('')) $true
$p.Stop(); $words = [IO.File]::ReadAllText("$f\settings.json")
Check 'no clips, names or searches in the file' ($words -match 'made-up|secret|one more') $false
$p = NewPanel; [void]$p.Start($f); Check 'after a restart' "$((View $p).total) $(Now-Set $p)" '10 0 10 50'; $p.Stop()
foreach ($n in 'json', 'bak') { [IO.File]::WriteAllText("$f\settings.$n", 'damaged') }
$p = NewPanel; $p.ClockShift = [TimeSpan]::FromDays(300); [void]$p.Start($f); $p.Tick()
Check 'damaged settings clear nothing' "$((View $p).total) $($p.TrySettings('{}') | ConvertFrom-Json | ForEach-Object clears)" '10 10'
Check 'the panel says so' ((View $p).notice -like "Your settings couldn't be read*") $true
Check 'and the window' (($p.ReadSettings() | ConvertFrom-Json).message -like "Your settings couldn't be read*") $true
[void]$p.SaveSettings('{"clearDays":0}'); $p.Tick(); Check 'OK makes them count again' "$((View $p).total) $(($p.ReadSettings() | ConvertFrom-Json).message)" '10 '
$p.Stop()
Check 'before it starts' (IsError $p.ReadSettings()) $true
