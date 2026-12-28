# Signs one file for build.ps1, on GitHub. The certificate comes from the repository secrets SIGN_PFX (the .pfx file, as base64)
# and SIGN_PFX_PASSWORD. SHA-256, with a time stamp, so the signature outlasts the certificate.
# Stops if a secret is missing. Never prints who the certificate belongs to: a public repository's logs are public too.
param([Parameter(Mandatory)][string]$Path)
$ErrorActionPreference = 'Stop'
if (-not $env:SIGN_PFX -or -not $env:SIGN_PFX_PASSWORD) { throw 'The SIGN_PFX and SIGN_PFX_PASSWORD secrets are not set, so nothing is signed.' }
try { $cert = New-Object Security.Cryptography.X509Certificates.X509Certificate2 ([Convert]::FromBase64String($env:SIGN_PFX)), $env:SIGN_PFX_PASSWORD }
catch { throw 'The certificate could not be opened. Check both secrets.' }
try {
    if ($cert.NotAfter -lt (Get-Date)) { throw 'The certificate has expired.' }
    # The time stamp server is sometimes busy, so try three times.
    foreach ($try in 1..3) {
        [void](Set-AuthenticodeSignature -FilePath $Path -Certificate $cert -HashAlgorithm SHA256 -TimestampServer 'http://timestamp.digicert.com')
        $s = Get-AuthenticodeSignature $Path
        if ($s.SignerCertificate -and $s.TimeStamperCertificate) { "Signed $(Split-Path $Path -Leaf)"; return }
        if ($try -lt 3) { Start-Sleep 5 }
    }
    throw "$(Split-Path $Path -Leaf) has no signature with a time stamp."
}
finally { $cert.Dispose() }
