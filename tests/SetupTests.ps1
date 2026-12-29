'== Installing'
# Made-up folders and a made-up registry key. The programs are tiny ones that are never started.
$SU = [ClipboardPanel.Setup]; $setupKey = 'Software\ClipboardPanelTests-' + [guid]::NewGuid().ToString('N'); $s1 = NewFolder; [void](New-Item -ItemType Directory $s1)
function Program-File([string]$Version) { $f = "$s1\$Version.exe"; Add-Type -OutputAssembly $f -OutputType ConsoleApplication -TypeDefinition "[assembly: System.Reflection.AssemblyVersion(""$Version"")] public static class P$($Version.Replace('.', '_')) { public static void Main() { } }"; $f }
$v1 = Program-File '2.0.1.0'; $v2 = Program-File '2.0.2.0'
function New-Places { $n = New-Object ClipboardPanel.Places; $d = NewFolder; $n.Program = "$d\Programs\Clipboard Panel\ClipboardPanel.exe"; $n.StartMenu = "$d\Start\Clipboard Panel.lnk"; $n.Clips = "$d\ClipboardPanel"; $n.Removed = "$d\removed.exe"; $k = "$setupKey\" + [guid]::NewGuid().ToString('N'); $n.RunKey = "$k\Run"; $n.ApprovedKey = "$k\Approved"; $n.AppsKey = "$k\Apps"; $n }
function New-Setup($Places, [string]$From) {
    $x = New-Object ClipboardPanel.Setup $Places, $From; $script:did = @(); $script:canClose = $true
    $x.Ask = { param($text, $usual) $script:did += 'ask ' + ($text -split "[?\n]")[0]; if ($null -ne $script:answers -and $script:answers.Count) { $a, $script:answers = $script:answers; $a } else { $usual } }
    $x.Say = { param($text) $script:did += "say $text" }; $x.Launch = { param($p) $script:did += 'launch' }; $x.CloseRunning = { $script:did += 'close'; $script:canClose }; $x
}
function Did { $script:did -join ' | ' }
function Reg-Value([string]$Key, [string]$Name) { $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($Key); if ($k) { $k.GetValue($Name); $k.Dispose() } }
function Version-There { if (Test-Path $pl.Program) { [Diagnostics.FileVersionInfo]::GetVersionInfo($pl.Program).FileVersion } else { 'none' } }
function Everything { "$(Version-There) $(Test-Path $pl.StartMenu) $(Reg-Value $pl.RunKey 'Clipboard Panel') $(Reg-Value $pl.AppsKey 'DisplayVersion')".Replace($pl.Program, 'program') }
try {
    $pl = New-Places; $script:answers = @($false); $s = New-Setup $pl $v1
    Check 'it asks first, and No does nothing' "$($s.Open()) $(Did) $(Everything)" 'False ask Install Clipboard Panel none False  '
    $script:answers = @($true); $s = New-Setup $pl $v1; Check 'Yes installs it and starts the installed one' "$($s.Open()) $(Did)" 'False ask Install Clipboard Panel | close | launch'
    Check 'the program, Start menu, start with Windows and list of apps' (Everything) '2.0.1.0 True "program" 2.0.1.0'
    Check 'the same file' (Get-FileHash $pl.Program).Hash (Get-FileHash $v1).Hash
    Check 'how it is removed' (Reg-Value $pl.AppsKey 'UninstallString').Replace($pl.Program, 'program') '"program" --remove'
    $shell = New-Object -ComObject WScript.Shell; Check 'the Start menu opens the installed one' $shell.CreateShortcut($pl.StartMenu).TargetPath $pl.Program
    Check 'the installed one is the panel, and asks nothing' "$((New-Setup $pl $pl.Program).Open()) $(Did)" 'True '
    $s = New-Setup $pl $v1; Check 'the same version again only starts it' "$($s.Open()) $(Did)" 'False launch'

    '== Starting with Windows'
    Check 'on at first' $s.StartsWithWindows $true; $s.StartsWithWindows = $false; Check 'off' "$($s.StartsWithWindows) $(Reg-Value $pl.RunKey 'Clipboard Panel')" 'False '
    $s.StartsWithWindows = $true; $k = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($pl.ApprovedKey)
    $k.SetValue('Clipboard Panel', [byte[]](3, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8)); Check 'turned off in Task Manager' $s.StartsWithWindows $false
    $k.SetValue('Clipboard Panel', [byte[]](2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)); Check 'and on there' $s.StartsWithWindows $true
    $k.SetValue('Clipboard Panel', [byte[]](3, 0, 0, 0)); $s.StartsWithWindows = $true; Check 'turned on in the menu, it is really on' $s.StartsWithWindows $true; $k.Dispose()

    '== Updating'
    $s.StartsWithWindows = $false; $s = New-Setup $pl $v2; Check 'a newer one closes the panel, replaces it and starts it, without asking' "$($s.Open()) $(Did)" 'False close | launch'
    Check 'and leaves Start with Windows off' (Everything) '2.0.2.0 True  2.0.2.0'
    $s = New-Setup $pl $v1; Check 'an older one says so and changes nothing' "$($s.Open()) $(Did) $(Everything)" 'False say A newer Clipboard Panel (2.0.2.0) is already installed, so nothing was changed. 2.0.2.0 True  2.0.2.0'
    $pl = New-Places; $script:answers = @($true); [void](New-Setup $pl $v1).Open()
    $s = New-Setup $pl $v2; $script:canClose = $false; [void]$s.Open(); Check 'if the panel does not close, nothing changes' "$(Did) $(Version-There)" 'close | say Clipboard Panel is still open, so nothing was changed. Close it, then open this again. 2.0.1.0'
    $f = [IO.File]::Open($pl.Program, 'Open', 'Read', 'Read'); $s = New-Setup $pl $v2; $s.WaitSeconds = 0.3; [void]$s.Open(); $f.Dispose(); Check 'if the file is held, the old one stays, and is started again' "$((Did) -replace '\(.*\)', '()') $(Version-There)" "close | say Clipboard Panel couldn't be installed. () | launch 2.0.1.0"
    $f = [IO.File]::Open($pl.Program, 'Open', 'Read', 'Read'); $late = [PowerShell]::Create().AddScript({ param($f) Start-Sleep -Milliseconds 400; $f.Dispose() }).AddArgument($f); $h = $late.BeginInvoke()
    $s = New-Setup $pl $v2; [void]$s.Open(); $late.EndInvoke($h); Check 'one that is let go a moment later is waited for' "$(Did) $(Version-There)" 'close | launch 2.0.2.0'
    # Cut off at each point
    $pl = New-Places; [void](New-Item -ItemType Directory (Split-Path $pl.Program)); [IO.File]::WriteAllText("$($pl.Program).new", 'half'); $script:answers = @($true); [void](New-Setup $pl $v1).Open(); Check 'cut off while copying: it installs as usual' "$(Everything) $(Test-Path "$($pl.Program).new")" '2.0.1.0 True "program" 2.0.1.0 False'
    $pl = New-Places; [void](New-Item -ItemType Directory (Split-Path $pl.Program)); Copy-Item $v1 $pl.Program; $script:answers = @($true); $s = New-Setup $pl $v1; [void]$s.Open(); Check 'cut off before the list of apps: it asks and installs again' "$(Did) $(Everything)" 'ask Install Clipboard Panel | close | launch 2.0.1.0 True "program" 2.0.1.0'
    $pl2 = $pl; $pl = New-Places; $script:answers = @($true); [void](New-Setup $pl $v1).Open(); [IO.File]::WriteAllText("$($pl.Program).new", 'half'); Check 'cut off while updating: the old one still works' "$(Version-There) $((New-Setup $pl $pl.Program).Open())" '2.0.1.0 True'
    [IO.File]::Delete($pl.Program); $script:answers = @($true); $s = New-Setup $pl $v1; [void]$s.Open(); Check 'its file is gone: it asks and installs again' "$(Did) $(Version-There)" 'ask Install Clipboard Panel | close | launch 2.0.1.0'

    '== Removing'
    function Saved-Clips { [void](New-Item -ItemType Directory "$($pl.Clips)\clips", "$($pl.Clips)\page\look" -Force); 'list.dat', 'settings.json', 'window.json', 'clips\a.dat', 'page\main.html' | ForEach-Object { [IO.File]::WriteAllText("$($pl.Clips)\$_", 'x') } }
    function Left { (@(Get-ChildItem $pl.Clips -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object Name | Sort-Object) -join ' ') }
    Saved-Clips; $script:answers = @($false); $s = New-Setup $pl $pl.Program; $s.Remove(); Check 'No: nothing is removed' "$(Did) $(Everything)" 'ask Remove Clipboard Panel from this PC 2.0.1.0 True "program" 2.0.1.0'
    $script:answers = @(); $s = New-Setup $pl $pl.Program; $s.Remove(); Check 'just pressing Enter keeps everything' "$(Did) $(Version-There)" 'ask Remove Clipboard Panel from this PC 2.0.1.0'
    $script:answers = @($true, $true); $s = New-Setup $pl $pl.Program; $f = [IO.File]::Open("$($pl.Clips)\panel.lock", 'Create', 'ReadWrite', 'None'); $s.Remove(); $f.Dispose(); [IO.File]::Delete("$($pl.Clips)\panel.lock")
    Check 'while the gadget has the clips, nothing is removed' "$((Did) -like '*say Your saved clips are open in the Clipboard Panel gadget*') $(Everything) $(Left)" 'True 2.0.1.0 True "program" 2.0.1.0 a.dat list.dat main.html settings.json window.json'
    $script:answers = @($true, $true); $s = New-Setup $pl $pl.Program; $script:canClose = $false; $s.Remove(); Check 'while the panel stays open, neither' "$((Did) -like '*still open, so nothing was removed*') $(Version-There)" 'True 2.0.1.0'
    $script:answers = @($true); $s = New-Setup $pl $pl.Program; $s.Remove()
    Check 'removed, and the clips stay' "$(Everything)| $(Left) | $(Test-Path (Split-Path $pl.Program)) $($script:did[-1])" 'none False  | a.dat list.dat settings.json window.json | False say Clipboard Panel was removed. Your saved clips are still on this PC.'
    $script:answers = @($true); [void](New-Setup $pl $v2).Open(); Check 'installed again, the clips are there' "$(Everything) $(Left)" '2.0.2.0 True "program" 2.0.2.0 a.dat list.dat settings.json window.json'
    $held = [IO.File]::Open($pl.Program, 'Open', 'Read', 'Read, Delete'); $script:answers = @($true, $true); $s = New-Setup $pl $pl.Program; $s.Remove(); $held.Dispose()
    Check 'removed with the clips, while the program runs' "$(Everything)| $(Test-Path $pl.Clips) $($script:did[-1])" 'none False  | False say Clipboard Panel and your saved clips were removed.'
}
finally { [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($setupKey, $false) }
Check 'the made-up registry key is gone' ($null -eq [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($setupKey)) $true

'== The settings window beside the panel'
function Beside($Panel) { $q = [ClipboardPanel.Placement]::Beside($Panel, (New-Object Drawing.Size 306, 475), (New-Object Drawing.Rectangle 0, 0, 1920, 1040)); "$($q.X),$($q.Y)" }
Check 'left of a panel at the right edge' (Beside (New-Object Drawing.Rectangle 1632, 8, 280, 1000)) '1318,8'
Check 'right of one at the left edge' (Beside (New-Object Drawing.Rectangle 0, 100, 280, 900)) '288,100'
Check 'never off the bottom' (Beside (New-Object Drawing.Rectangle 0, 800, 280, 240)) '288,565'
Check 'no room on either side: over it, all on the screen' (Beside (New-Object Drawing.Rectangle 200, 8, 1600, 1000)) '0,8'
