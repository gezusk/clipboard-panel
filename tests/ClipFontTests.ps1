'== The font a clip was copied in'
$CF = [ClipboardPanel.ClipFont]
function FontOf([string]$Rtf, [string]$Html) {
    $r = $null; $h = $null; if ($Rtf) { $r = Ascii $Rtf }; if ($Html) { $h = Ascii $Html }
    $l = $CF::Read($r, $h); "$($l.Name)$(if ($l.Bold) { ' bold' })$(if ($l.Italic) { ' italic' })"
}
$table = '{\fonttbl{\f0\fnil\fcharset0 Calibri;}{\f1\froman\fcharset0 Times New Roman;}{\f2\fmodern\fcharset0 Consolas;}{\f3\fnil\fcharset2 Symbol;}{\f9\fnil No Such Font;}}'
Check 'rtf: Calibri bold' (FontOf "{\rtf1\ansi\deff1$table\pard\f0\b\fs22 Words\par}") 'Calibri bold'
Check 'rtf: Times New Roman italic' (FontOf "{\rtf1\ansi\deff0$table{\f1\i Words} more}") 'Times New Roman italic'
Check 'rtf: the first font used, not the first listed' (FontOf "{\rtf1\ansi\deff0$table\pard{\f1 }{\b\f2 Code}{\f0 words}}") 'Consolas bold'
Check 'rtf: the usual font when none is named' (FontOf "{\rtf1\ansi\deff1$table\pard Words}") 'Times New Roman'
Check 'rtf: bold turned off again' (FontOf "{\rtf1$table\f0\b\i\b0 Words}") 'Calibri italic'
Check 'rtf: plain clears it' (FontOf "{\rtf1\deff2$table\f0\b\plain Words}") 'Consolas'
Check 'rtf: a letter written as a code counts' (FontOf "{\rtf1$table{\f2\'e9}{\f0 words}}") 'Consolas'
Check 'rtf: so does one written as a number' (FontOf "{\rtf1$table{\f2\u233?}{\f0 words}}") 'Consolas'
Check 'rtf: a bullet is not the text' (FontOf "{\rtf1$table{\listtext\f3\'b7\tab}\f0 Words}") 'Calibri'
Check 'rtf: hidden text is not either' (FontOf "{\rtf1$table{\v\f1 secret}\f0 Words}") 'Calibri'
Check 'rtf: a font list without inner braces' (FontOf '{\rtf1{\fonttbl\f0\fswiss Arial;\f1\froman Times New Roman;}\f1 Words}') 'Times New Roman'
$word = '{\rtf1\adeflang1025\ansi\ansicpg1252\uc1\adeff31507\deff0\stshfdbch31506\themelang1033{\fonttbl{\f0\fbidi \froman\fcharset0\fprq2{\*\panose 02020603050405020304}Times New Roman;}{\f34\fbidi \froman\fcharset0\fprq2{\*\panose 02040503050406030204}Cambria Math;}{\flominor\f31506\fbidi \fswiss\fcharset0\fprq2{\*\panose 020f0502020204030204}Calibri;}{\f43\fbidi \fswiss\fcharset0\fprq2 Arial{\*\falt Helvetica};}}' +
    '{\colortbl;\red0\green0\blue0;}{\*\defchp \f31506\fs22 }{\stylesheet{\ql \li0\f31506\fs22 \snext0 Normal;}{\s1\b\f34 heading 1;}}{\*\generator Microsoft Word 16;}{\info{\author Made Up}{\title Nothing}}{\*\themedata 504b0304}' +
    '\pard\plain \ltrpar\ql \li0\ri0\rtlch\fcs1 \af31507\afs22\alang1025 \ltrch\fcs0 \f31506\fs22\lang1033 {\rtlch\fcs1 \ab\af43 \ltrch\fcs0 \b\f43\insrsid123 Words from Word}{\f0 later}\par }'
Check 'rtf the way Word writes it' (FontOf $word) 'Arial bold'
$excel = '{\rtf1\ansi\ansicpg1252\deff0{\fonttbl{\f0\fnil \fcharset0 Aptos Narrow;}{\f1\fnil \fcharset0 Calibri;}}{\colortbl;\red0\green0\blue0;}\trowd\trgaph30\trleft-30\cellx1000\pard\plain \intbl\ql\f1\fs22\cf1\i Cell\cell\row}'
Check 'rtf the way Excel writes it' (FontOf $excel) 'Calibri italic'
Check 'html: Calibri bold' (FontOf '' '<html><body><!--StartFragment--><b style="font-family:Calibri">Words</b><!--EndFragment--></body></html>') 'Calibri bold'
Check 'html: Times New Roman italic' (FontOf '' '<p style=''font-family:"Times New Roman",serif''><i>Words</i></p>') 'Times New Roman italic'
Check 'html: the first font used' (FontOf '' '<style>p{font-family:Arial}</style><div style="font-family:Arial"> &nbsp;<span style="font-family:Consolas">Code</span> words</div>') 'Consolas'
Check 'html: the first installed font of a list' (FontOf '' '<span style="font-family:&quot;No Such Font&quot;, Consolas, monospace">x</span>') 'Consolas'
Check 'html: font tags' (FontOf '' '<font face="Arial, Calibri">x</font>') 'Arial'
Check 'html: headings are bold' (FontOf '' '<h2>x</h2>') ' bold'
Check 'html: weight 400 inside bold' (FontOf '' '<b style="font-weight:normal"><span style="font-family:Arial;font-weight:400;font-style:italic">x</span></b>') 'Arial italic'
Check 'html: closed tags no longer count' (FontOf '' '<b><i></i></b><br><span>x</span>') ''
$office = "Version:1.0`r`nStartHTML:0000000105`r`nStartFragment:0000000105`r`n`r`n<html xmlns:o=""urn:x""><head><title>Not this</title><style><!-- /* Font Definitions */ @font-face {font-family:Cambria; panose-1:2 4 5;} p.MsoNormal, li.MsoNormal {margin:0in; font-size:11.0pt; font-family:""Calibri"",sans-serif;} h1 {font-family:Arial; font-weight:bold;} .xl65 {font-family:Consolas, monospace; font-style:italic;} --></style></head><body lang=EN-US>"
Check 'html the way Word and Outlook write it' (FontOf '' "$office<!--StartFragment--><p class=MsoNormal><b>Words<o:p></o:p></b></p><!--EndFragment--></body></html>") 'Calibri bold'
Check 'html the way Excel writes it' (FontOf '' "$office<table><tr><!--StartFragment--><td height=20 class=xl65 style='height:15.0pt'>Cell</td><!--EndFragment--></tr></table></body></html>") 'Consolas italic'
Check 'html the way Chrome writes it' (FontOf '' "Version:0.9`r`nStartHTML:0000000105`r`n<html>`r`n<body>`r`n<!--StartFragment--><span style=""color: rgb(32, 33, 34); font-family: Arial, sans-serif; font-size: 16px; font-style: normal; font-weight: 700; display: inline !important; float: none;"">Words</span><!--EndFragment-->`r`n</body>`r`n</html>") 'Arial bold'
Check 'rtf comes first' (FontOf "{\rtf1$table\f0 x}" '<span style="font-family:Arial">x</span>') 'Calibri'
Check 'html when the rtf has no usable font' (FontOf "{\rtf1$table\f9 x}" '<span style="font-family:Arial">x</span>') 'Arial'

'== Falling back'
Check 'plain text' (FontOf '' '') ''
Check 'a font that is not installed' (FontOf "{\rtf1$table\f9\b x}") ' bold'
foreach ($bad in '{\rtf1', '{\rtf1{\fonttbl{\f0', '}}}}', '{\rtf1\f', '\', "{\rtf1\'", '{\rtf1\bin99999999 x}', '{\rtf1\bin-5 x}', '{\rtf1\f99999999999999999999 x}', 'not rtf at all') { Check "damaged rtf: $bad" (Throws { $CF::Read((Ascii $bad), $null) }) 'nothing' }
foreach ($bad in '<', '<b', '<b style="', '&', '&#', '</b></b>', '<style>', '<!--', '<style>p{', '<b style="font-family">x', '<b style=":;:">x') { Check "damaged html: $bad" (Throws { $CF::Read($null, (Ascii $bad)) }) 'nothing' }
Check 'an unsafe font name' (FontOf '' '<span style="font-family:x;background:url(http://a.example)">x</span>') ''
Check 'an unsafe font name in rtf' (FontOf '{\rtf1{\fonttbl{\f0 x;background:url(http://a.example);}}\f0 x}') ''
foreach ($big in @('html: nothing but tags', $null, ('<p><b><span class=a>' * 262144)), @('html: closing tags', $null, ('<p>' * 800000 + '</b>' * 600000)), @('html: a long style list', $null, ('<style>' + '.a{font-family:Arial}' * 240000 + '</style>x')), @('rtf: braces', ('{\rtf1' + '{\b ' * 1250000), $null), @('rtf: pictures', ('{\rtf1{\pict ' + 'ab' * 2500000 + '}x}'), $null)) {
    $r = $null; $h = $null; if ($big[1]) { $r = Ascii $big[1] }; if ($big[2]) { $h = Ascii $big[2] }
    [void]$CF::Read($r, $h); $ms = Fastest { $CF::Read($r, $h) }; Check "5 MB, $($big[0]): $ms ms, under 100" ($ms -lt 100) $true
}

'== In the panel'
$folder = NewFolder; $p = NewPanel; [void]$p.Start($folder)
function Face($r) { "$($r.font)|$($r.bold)|$($r.italic)" }
Send $p (Data @{ UnicodeText = 'styled'; 'Rich Text Format' = (Raw (Ascii "{\rtf1$table\f0\b x}")) }); SendText $p 'plain'
Check 'formatted and plain' "$(Face (View $p).rows[1]) $(Face (View $p).rows[0])" 'Calibri|True|False |False|False'
Send $p (Data @{ UnicodeText = 'styled'; 'Rich Text Format' = (Raw (Ascii "{\rtf1$table\f2\i x}")) }); Check 'copied again in another font' (Face (View $p).rows[0]) 'Consolas|False|True'
[void]$p.Pin((View $p).rows[0].id, $true); SendText $p 'styled'; Check 'a pinned clip keeps its font, as it keeps its formatting' (Face (View $p 'pinned').rows[0]) 'Consolas|False|True'
Send $p (Data @{ UnicodeText = 'Tr0ub4dor&3'; 'Rich Text Format' = (Raw (Ascii "{\rtf1$table\f2\i x}")) }); Check 'the dots of a password-like clip are plain' (Face (View $p).rows[0]) '|False|False'
$p.Stop(); $p = NewPanel; [void]$p.Start($folder); Pump { (View $p 'pinned').rows[0].font }; Check 'after a restart' (Face (View $p 'pinned').rows[0]) 'Consolas|False|True'; $p.Stop()
$f2 = NewFolder; $st = New-Object ClipboardPanel.Store $f2; $c = NewClip 'saved'; $c.Font = 'Gone Font'; $c.LastCopied = [DateTime]::UtcNow; $st.SaveClip($c.Id, (NewPayload 'saved'), $null); $st.SaveList((StateOf $c)); $st.Dispose()
$p = NewPanel; [void]$p.Start($f2); Pump { $false } 1; Check 'a font uninstalled since then' (Face (View $p).rows[0]) '|False|False'; $p.Stop()
