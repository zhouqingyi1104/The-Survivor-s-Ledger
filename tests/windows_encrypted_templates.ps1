$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'tools/windows_templates.ps1')
$base = [IO.Path]::GetFullPath((Join-Path $repo 'build'))
$lab = Join-Path $base ('encrypted-template-test-' + [Guid]::NewGuid().ToString('N'))
$dir = Join-Path $lab 'template'
$pin = Join-Path $lab 'compiler-receipt.dpapi'
$receipt = Join-Path $dir 'provenance.json'
$engine = Join-Path $dir 'windows_release_x86_64.exe'
$version = '4.7.2.stable'
$keyId = 'a' * 64 # Synthetic public identifiers, no game encryption key in this test.
$source = 'ed1daf0bf001b61586d9930840f2f1394092c079'
$checks = 0
function Check($condition, [string]$label) {
    if (-not $condition) { throw "FAIL: $label" }
    $script:checks++
}
function Reject([scriptblock]$Action, [string]$message) {
    $failure = $null
    try { $null = & $Action } catch { $failure = $_.Exception.Message }
    Check ($failure -and $failure.Contains($message)) "expected '$message', got '$failure'"
}
function Write-Receipt {
    $records = @('version.txt', 'windows_release_x86_64.exe', 'icudt_godot.dat') | ForEach-Object {
        Get-LedgerFileRecord (Join-Path $dir $_) $_
    }
    [ordered]@{
        schema_version = 1; kind = 'godot-encrypted-template'; version = $version
        key_id = $keyId; source_commit = $source; files = @($records)
    } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $receipt -Encoding UTF8
}
function Enroll {
    # Model a separate trusted compiler run; each synthetic receipt gets a fresh pin.
    if ([IO.File]::Exists($pin)) { [IO.File]::Delete($pin) }
    Set-LedgerTemplateTrust $dir $pin $keyId
}
function Verify { Get-VerifiedWindowsTemplates $dir $version $keyId $pin }

try {
    Assert-LedgerPlainPath $base
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $dir 'version.txt'), $version)
    [IO.File]::WriteAllText((Join-Path $dir 'icudt_godot.dat'), 'fixture ICU')
    $pe = New-Object byte[] 256
    $pe[0] = 77; $pe[1] = 90; $pe[60] = 128; $pe[128] = 80; $pe[129] = 69
    $pe[132] = 0x64; $pe[133] = 0x86
    [IO.File]::WriteAllBytes($engine, $pe)
    Write-Receipt
    Reject { Verify } 'Missing independent encrypted template trust file'
    Reject { Get-VerifiedWindowsTemplates $dir $version } 'pinned official archive'
    Reject { Get-VerifiedWindowsTemplates $dir $version $keyId (Join-Path $dir 'supplied-trust') } 'outside the template directory'
    Enroll
    Reject { Set-LedgerTemplateTrust $dir $pin $keyId } 'fresh pending trust file'
    $verified = Verify
    Check ($verified.Manifest.kind -ceq 'godot-encrypted-template' -and $verified.Manifest.files.Count -eq 3) 'valid encrypted template rejected'
    $copy = Copy-VerifiedWindowsTemplates $verified (Join-Path $lab 'copy') $version
    Check ($copy.ManifestSha256 -ceq $verified.ManifestSha256 -and $copy.TrustFile -ceq $pin -and $copy.ExpectedKeyId -ceq $keyId) 'copy lost its independent trust pin'
    Reject { Get-VerifiedWindowsTemplates $dir $version ('b' * 64) $pin } 'cannot be authenticated'

    $pe[200] = 1
    [IO.File]::WriteAllBytes($engine, $pe)
    Reject { Verify } 'Template checksum or size mismatch'
    Write-Receipt # A replaced binary and a self-consistent manifest still fail.
    Reject { Verify } 'differs from the trusted compiler receipt'
    Reject { Copy-VerifiedWindowsTemplates $verified (Join-Path $lab 'changed') $version } 'differs from the trusted compiler receipt'
    Check (-not [IO.Directory]::Exists((Join-Path $lab 'changed'))) 'unauthenticated source copied'
    Enroll
    Reject { Copy-VerifiedWindowsTemplates $verified (Join-Path $lab 'rotated') $version } 'changed before copying'
    $null = Verify

    foreach ($change in @(@('kind', 'official'), @('source_commit', ('0' * 40)), @('key_id', ('b' * 64)), @('schema_version', '1'))) {
        Write-Receipt
        $manifest = Get-Content -LiteralPath $receipt -Raw -Encoding UTF8 | ConvertFrom-Json
        $manifest.($change[0]) = $change[1]
        $manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $receipt -Encoding UTF8
        Enroll
        Reject { Verify } 'kind, source commit, schema or key ID does not match'
    }
    Write-Receipt
    $manifest = Get-Content -LiteralPath $receipt -Raw -Encoding UTF8 | ConvertFrom-Json
    $manifest.files = @($manifest.files | Where-Object path -ne 'icudt_godot.dat')
    $manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $receipt -Encoding UTF8
    Enroll
    Reject { Verify } 'inventory must contain exactly'

    $pe[132] = 0x4c; $pe[133] = 0x01
    [IO.File]::WriteAllBytes($engine, $pe)
    Write-Receipt
    Enroll
    Reject { Verify } 'Expected a Windows x64 PE file'
    Write-Output "PASS encrypted template verification ($checks checks)"
} finally {
    if ([IO.Directory]::Exists($lab)) {
        Assert-LedgerPlainPath $lab
        $resolved = (Resolve-Path -LiteralPath $lab).ProviderPath
        if ($resolved -ne $lab -or [IO.Path]::GetDirectoryName($resolved) -ne $base) { throw 'Unexpected template fixture path.' }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
