'== Rules'
$R = [ClipboardPanel.Rules]
$pad = 'Aa1!' + ('x' * 60)
foreach ($s in 'Tr0ub4dor&3', 'Aa1!aaaa', "Aa1!aaaa`r`n", $pad) { Check "password-like, length $($s.Length)" $R::LooksSecret($s) $true }
foreach ($s in 'Aa1!aaa', ($pad + 'x'), 'DJZ23HQ2', 'password1!', 'two Words1!', 'https://a.example/B1', 'First.Last1@example.org',
    'C:\Users\Ab1', '\\server\Share1', '{0B7AD8D3-094a-44DE-A348-83C6C3FA347C}', '', $null) { Check "not password-like: $s" $R::LooksSecret($s) $false }

foreach ($s in 'https://example.com/a?b=1', 'http://example.com', " https://example.com `r`n") { Check "link: $($s.Trim())" $R::IsLink($s) $true }
foreach ($s in 'see https://example.com', 'example.com', 'javascript:alert(1)', 'file:///C:/a', "https://a.com`nhttps://b.com", 'https://', $null) { Check "not a link: $s" $R::IsLink($s) $false }

function Look([string[]]$Paths) { $R::LookOfFiles($Paths) }
foreach ($x in 'jpg jpeg png gif bmp webp tif heic'.Split(' ')) { Check ".$x" (Look "C:\none\a.$x") 'Picture' }
foreach ($x in 'mp3 wav m4a wma flac ogg'.Split(' ')) { Check ".$x" (Look "C:\none\a.$x") 'Audio' }
foreach ($x in 'mp4 mov avi mkv wmv webm m4v'.Split(' ')) { Check ".$x" (Look "C:\none\a.$x") 'Video' }
Check 'upper-case ending' (Look 'C:\none\A.JPG') 'Picture'
Check 'two pictures' (Look 'C:\none\a.jpg', 'C:\none\b.png') 'Picture'
Check 'picture and video' (Look 'C:\none\a.jpg', 'C:\none\b.mp4') 'Mixed'
Check 'picture and PDF' (Look 'C:\none\a.jpg', 'C:\none\b.pdf') 'Mixed'
Check 'spreadsheet' (Look 'C:\none\a.xlsx') 'File'
Check 'no ending' (Look 'C:\none\a') 'File'
Check 'folder' (Look $env:WINDIR) 'Folder'
foreach ($p in @{ Text = 'Text'; Link = 'Text'; Image = 'Media'; Picture = 'Media'; Audio = 'Media'; Video = 'Media'; File = 'Files'; Folder = 'Files'; Mixed = 'Files' }.GetEnumerator()) {
    Check "tab of $($p.Key)" $R::TabOf([ClipboardPanel.Look]$p.Key) $p.Value
}

'== Saved formats'
$sample = "Caf$([char]0xE9) $([char]::ConvertFromUtf32(0x1F600))"
$p = New-Object ClipboardPanel.Payload
$p.Formats['text'] = [Text.Encoding]::Unicode.GetBytes($sample)
$p.Formats['html'] = [Text.Encoding]::UTF8.GetBytes("<b>$sample</b>")
$p.Formats['rtf'] = [Text.Encoding]::ASCII.GetBytes('{\rtf1 a}')
$back = [ClipboardPanel.Payload]::FromBytes($p.ToBytes())
Check 'formats kept' $back.Formats.Count 3
foreach ($k in 'text', 'html', 'rtf') { Check "$k comes back" ([Convert]::ToBase64String($back.Formats[$k])) ([Convert]::ToBase64String($p.Formats[$k])) }
Check 'size' $p.Size ($p.Formats['text'].Length + $p.Formats['html'].Length + $p.Formats['rtf'].Length)
$bytes = $p.ToBytes()
Check 'cut short' (Throws { [ClipboardPanel.Payload]::FromBytes([byte[]]$bytes[0..($bytes.Length - 5)]) }) 'InvalidDataException'
Check 'not a clip' (Throws { [ClipboardPanel.Payload]::FromBytes([byte[]](1..40)) }) 'InvalidDataException'
Check 'nothing' (Throws { [ClipboardPanel.Payload]::FromBytes((New-Object byte[] 0)) }) 'InvalidDataException'
