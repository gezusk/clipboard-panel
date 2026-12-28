'== Reading a copy'
$Rec = [ClipboardPanel.Recorder]
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System.Runtime.InteropServices.ComTypes;
public class HalfBusy : System.Windows.Forms.DataObject {
    public string Fails;
    public override object GetData(string format, bool autoConvert) { return format == Fails ? null : base.GetData(format, autoConvert); }
}
// Hides everything but the OLE side, which is all another program's copy offers.
public class OleOnly : IDataObject {
    private readonly IDataObject from;
    public OleOnly(System.Windows.Forms.DataObject d) { from = d; }
    public void GetData(ref FORMATETC f, out STGMEDIUM m) { from.GetData(ref f, out m); }
    public void GetDataHere(ref FORMATETC f, ref STGMEDIUM m) { from.GetDataHere(ref f, ref m); }
    public int QueryGetData(ref FORMATETC f) { return from.QueryGetData(ref f); }
    public int GetCanonicalFormatEtc(ref FORMATETC i, out FORMATETC o) { return from.GetCanonicalFormatEtc(ref i, out o); }
    public void SetData(ref FORMATETC f, ref STGMEDIUM m, bool release) { from.SetData(ref f, ref m, release); }
    public IEnumFORMATETC EnumFormatEtc(DATADIR d) { return from.EnumFormatEtc(d); }
    public int DAdvise(ref FORMATETC f, ADVF a, IAdviseSink s, out int c) { return from.DAdvise(ref f, a, s, out c); }
    public void DUnadvise(int c) { from.DUnadvise(c); }
    public int EnumDAdvise(out IEnumSTATDATA e) { return from.EnumDAdvise(out e); }
}
'@
$sample = "Caf$([char]0xE9)  one`r`n`ttwo"
$c = ReadCopy (Data @{ UnicodeText = $sample; 'HTML Format' = (Raw (Ascii "Version:0.9`r`n<b>caf$([char]0xE9)</b>`0junk")); 'Rich Text Format' = (Raw (Ascii '{\rtf1 a}')) })
Check 'text tab' $c.Clip.Tab 'Text'
Check 'text title is one line' $c.Clip.Title "Caf$([char]0xE9) one two"
Check 'program' $c.Clip.Source 'notepad'
Check 'text kept exactly' (TextOf $c.Payload) $sample
Check 'html kept up to its end' ([Text.Encoding]::UTF8.GetString($c.Payload.Formats['html'])) "Version:0.9`r`n<b>caf$([char]0xE9)</b>"
Check 'rtf kept' ([Text.Encoding]::UTF8.GetString($c.Payload.Formats['rtf'])) '{\rtf1 a}'
Check 'size' $c.Clip.Bytes $c.Payload.Size
Check 'ordinary text is not hidden' ($null -eq $c.Clip.SecretUntil) $true
Check 'link' (ReadCopy (Data @{ UnicodeText = 'https://example.com' })).Clip.Look 'Link'
Check 'long title is cut' (ReadCopy (Data @{ UnicodeText = 'x' * 5000 })).Clip.Title.Length 300
Check 'blank text has a title' (ReadCopy (Data @{ UnicodeText = "`r`n " })).Clip.Title '(blank text)'
Check 'same text, other formatting: same clip' ((ReadCopy (Data @{ UnicodeText = $sample })).Clip.Hash -eq $c.Clip.Hash) $true
Check 'other text: other clip' ((ReadCopy (Data @{ UnicodeText = "$sample." })).Clip.Hash -eq $c.Clip.Hash) $false
$pw = ReadCopy (Data @{ UnicodeText = 'Tr0ub4dor&3' })
Check 'password-like lasts 60 seconds' ([int]($pw.Clip.SecretUntil - $pw.At).TotalSeconds) 60

$pic = ReadCopy (Data @{ Bitmap = (Colored 1000 500) })
Check 'image look' $pic.Clip.Look 'Image'
Check 'image title' $pic.Clip.Title 'Picture'
Check 'image detail' $pic.Clip.Detail '1000 x 500'
Check 'image kept full size' (PngSize $pic.Payload.Formats['png']) '1000x500'
Check 'image counts toward the image limit' ($pic.Clip.ImageBytes -eq $pic.Payload.Size -and $pic.Clip.ImageBytes -gt 0) $true
Check 'thumbnail' (PngSize $pic.Thumb) '384x192'
Check 'small images are not enlarged' (PngSize (ReadCopy (Data @{ Bitmap = (Colored 20 10) })).Thumb) '20x10'
Check 'very wide image' (PngSize (ReadCopy (Data @{ Bitmap = (Colored 3000 1) })).Thumb) '440x1'
Check 'same picture again: same clip' ((ReadCopy (Data @{ Bitmap = (Colored 1000 500) })).Clip.Hash -eq $pic.Clip.Hash) $true
Check 'text wins over picture' (ReadCopy (Data @{ UnicodeText = 'cell'; Bitmap = (Colored 20 10) })).Clip.Look 'Text'
Check 'picture wins over blank text' (ReadCopy (Data @{ UnicodeText = ' '; Bitmap = (Colored 20 10) })).Clip.Look 'Image'
Check 'picture wins over its temporary file' (ReadCopy (Data @{ FileDrop = [string[]]('C:\none\t.png'); Bitmap = (Colored 20 10) })).Clip.Look 'Image'
$clear = New-Object Drawing.Bitmap 8, 8
$s = New-Object IO.MemoryStream; $clear.Save($s, [Drawing.Imaging.ImageFormat]::Png)
$see = ReadCopy (Data @{ PNG = (Raw ($s.ToArray() + [byte[]](9, 9, 9))); Bitmap = (Colored 8 8) })
$i = [Drawing.Bitmap][Drawing.Image]::FromStream((New-Object IO.MemoryStream (, [byte[]]$see.Payload.Formats['png'])))
Check 'see-through pictures stay see-through' $i.GetPixel(1, 1).A 0
Check 'a broken PNG falls back to the picture' (ReadCopy (Data @{ PNG = (Raw ([byte[]](1..30))); Bitmap = (Colored 9 8) })).Clip.Detail '9 x 8'

$work = NewFolder; [void](New-Item -ItemType Directory "$work\Printer drivers", "$work\Docs")
$photo = "$work\Docs\Field day.png"; $b = Colored 600 300; $b.Save($photo); $b.Dispose()
function Files([string[]]$Paths) { ReadCopy (Data @{ FileDrop = $Paths }) 'explorer' }
$f = Files "$work\Docs\Room list.xlsx"
Check 'file' "$($f.Clip.Tab), $($f.Clip.Title), $($f.Clip.Detail)" 'Files, Room list.xlsx, Docs'
Check 'file: only the location is kept' (($f.Payload.Formats.Keys -join ',') + ' ' + [Text.Encoding]::Unicode.GetString($f.Payload.Formats['files'])) "files $work\Docs\Room list.xlsx"
$f = Files "$work\Printer drivers"; Check 'folder' "$($f.Clip.Title), $($f.Clip.Detail)" 'Printer drivers, Folder'
$f = Files "$work\Docs\a.txt", "$work\Docs\b.pdf"; Check 'two files' "$($f.Clip.Title), $($f.Clip.Detail)" '2 files, Docs'
$f = Files "$work\Docs\a.txt", "$work\Printer drivers"; Check 'mixed' "$($f.Clip.Tab), $($f.Clip.Title)" 'Files, 2 items'
$f = Files 'C:\none\a.mp4'; Check 'video' "$($f.Clip.Tab), $($f.Clip.Title), $($f.Clip.Detail)" 'Media, a.mp4, Video'
$f = Files 'C:\'; Check 'whole drive' "$($f.Clip.Title), $($f.Clip.Detail)" 'C:\, Folder'
$f = Files $photo; Check 'picture file' "$($f.Clip.Tab), $($f.Clip.Title), $($f.Clip.HasThumb), $(PngSize $f.Thumb)" 'Media, Field day.png, True, 384x192'
Check 'picture file uses no image space' $f.Clip.ImageBytes 0
Check 'missing picture file' (Files 'C:\none\a.png').Clip.HasThumb $false
[IO.File]::Delete($photo); Check 'the original was not left open' (Test-Path $photo) $false

'== Copies that are not recorded'
$one = [BitConverter]::GetBytes(1); $zero = [BitConverter]::GetBytes(0)
foreach ($m in @{ ExcludeClipboardContentFromMonitorProcessing = $one }, @{ 'Clipboard Viewer Ignore' = $one }, @{ CanIncludeInClipboardHistory = $zero }) {
    $k = @($m.Keys)[0]; $c = ReadCopy (Data @{ UnicodeText = 'pw'; $k = (Raw $m[$k]) })
    Check "private: $k" "$($c.Skip), $($null -eq $c.Clip), $($null -eq $c.Payload)" 'Private, True, True'
}
Check 'history allowed' (ReadCopy (Data @{ UnicodeText = 'ok'; CanIncludeInClipboardHistory = (Raw $one) })).Skip 'None'
Check 'nothing usable' (ReadCopy (Data @{})).Skip 'Empty'
Check 'empty text' (ReadCopy (Data @{ UnicodeText = '' })).Skip 'Empty'
Check 'no data at all' (ReadCopy $null).Skip 'Empty'
$max = 25MB
Check 'exactly 50 MB is kept' (ReadCopy (Data @{ UnicodeText = 'a' * $max })).Skip 'None'
Check 'over 50 MB' (ReadCopy (Data @{ UnicodeText = 'a' * ($max + 1) })).Skip 'TooLarge'
$h = New-Object HalfBusy; $h.SetData('UnicodeText', $false, 'words'); $h.Fails = 'UnicodeText'
Check 'text that cannot be read yet is tried again' (Throws { $Rec::Read($h, 'x', $false) }) 'ClipboardBusyException'
Check 'and on the last try too' (Throws { $Rec::Read($h, 'x', $true) }) 'ClipboardBusyException'

'== Putting a clip back'
function Restored($c, [bool]$Secret = $false) { , $Rec::Build($c.Payload, $c.Clip.Id, $Secret) }
$c = ReadCopy (Data @{ UnicodeText = $sample; 'HTML Format' = (Raw (Ascii '<b>x</b>')); 'Rich Text Format' = (Raw (Ascii '{\rtf1 a}')) })
$d = Restored $c
Check 'text' $d.GetData('UnicodeText', $false) $sample
Check 'html' ([Text.Encoding]::UTF8.GetString($d.GetData('HTML Format', $false).ToArray())) "<b>x</b>`0"
Check 'rtf' ([Text.Encoding]::UTF8.GetString($d.GetData('Rich Text Format', $false).ToArray())) "{\rtf1 a}`0"
Check 'not recorded again' (ReadCopy $d).Skip 'Own'
Check 'ordinary clips are open to Windows history' $d.GetDataPresent('CanIncludeInClipboardHistory', $false) $false
$d = Restored $c $true
Check 'password-like clips are marked private' ([ClipboardPanel.Rules]::IsPrivate($d)) $true
Check 'and kept out of Windows history' ($d.GetData('CanIncludeInClipboardHistory', $false).ToArray() -join ',') '0,0,0,0'
$d = Restored $pic
Check 'picture' "$($d.GetData('Bitmap', $false).Width)x$($d.GetData('Bitmap', $false).Height)" '1000x500'
Check 'picture as PNG' (PngSize $d.GetData('PNG', $false).ToArray()) '1000x500'
Check 'see-through becomes white for older programs' (Restored $see).GetData('Bitmap', $false).GetPixel(1, 1).ToArgb() ([Drawing.Color]::White.ToArgb())
$d = Restored (Files 'C:\none\a.txt', 'C:\none\b.txt')
Check 'files' ($d.GetData('FileDrop', $false) -join '|') 'C:\none\a.txt|C:\none\b.txt'

'== The same, the way Windows passes copies between programs'
function ViaOle($d) { , (New-Object Windows.Forms.DataObject (New-Object OleOnly $d)) }
$html = "Version:0.9`r`n<b>caf$([char]0xE9) $([char]::ConvertFromUtf32(0x1F600))</b>"
$c = ReadCopy (ViaOle (Data @{ UnicodeText = $sample; 'HTML Format' = (Raw (Ascii "$html`0")); 'Rich Text Format' = (Raw (Ascii "{\rtf1 a}`0")) }))
Check 'text' (TextOf $c.Payload) $sample
Check 'html, accents and emoji intact' ([Text.Encoding]::UTF8.GetString($c.Payload.Formats['html'])) $html
Check 'rtf' ([Text.Encoding]::UTF8.GetString($c.Payload.Formats['rtf'])) '{\rtf1 a}'
$again = ViaOle (Restored $c)
Check 'put back: text' $again.GetData('UnicodeText', $false) $sample
Check 'put back: html, byte for byte' ([Convert]::ToBase64String($Rec::Read((ViaOle (Data @{ UnicodeText = 'x'; 'HTML Format' = (Raw $c.Payload.Formats['html']) })), '', $false).Payload.Formats['html'])) ([Convert]::ToBase64String($c.Payload.Formats['html']))
Check 'put back: recognized as its own' (ReadCopy $again).Skip 'Own'
Check 'put back: password-like is private' ([ClipboardPanel.Rules]::IsPrivate((ViaOle (Restored $c $true)))) $true
$m = ReadCopy (ViaOle (Data @{ Bitmap = (Colored 1000 500) }))
Check 'picture' "$($m.Clip.Look) $($m.Clip.Detail)" 'Image 1000 x 500'
$i = [Drawing.Bitmap](ViaOle (Restored $m)).GetData('Bitmap', $false)
Check 'put back: picture' "$($i.Width)x$($i.Height) $($i.GetPixel(5, 5).ToArgb() -eq [Drawing.Color]::Orange.ToArgb())" '1000x500 True'
$f = ReadCopy (ViaOle (Data @{ FileDrop = [string[]]('C:\none\a.txt', "C:\none\caf$([char]0xE9).txt") }))
Check 'files' $f.Clip.Title '2 files'
Check 'put back: files' ((ViaOle (Restored $f)).GetData('FileDrop', $false) -join '|') "C:\none\a.txt|C:\none\caf$([char]0xE9).txt"
$c = ReadCopy (ViaOle (Data @{ UnicodeText = 'pw'; CanIncludeInClipboardHistory = (Raw $zero) }))
Check 'private' $c.Skip 'Private'
