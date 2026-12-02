# Targeted regressions for the standalone release PCK content gate. No engine needed.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'fixtures/release_pack.ps1')
$check = Join-Path $PSScriptRoot '../tools/assert_release_pack.ps1'
$pack = [IO.Path]::GetTempFileName()
$utf8 = [Text.Encoding]::UTF8
$checks = 0
function Expect-Rejection([string]$Message, [hashtable]$Options = @{}) {
    try { $null = & $check -PackPath $pack @Options }
    catch {
        if ($_.Exception.Message -notlike "*$Message*") { throw }
        $script:checks++
        return
    }
    throw "Release PCK check should have failed: $Message"
}
try {
    New-ReleasePackFixture -Path $pack
    $null = & $check -PackPath $pack
    $checks++
    foreach ($path in @('scripts/game.GD', 'notes/experiment.tres', 'assets/dev/symbols.PdB', 'assets/dev/build.PSM1', 'scripts/legacy.Cs', 'assets/source.cpp', 'data/schema.h', 'scripts/preview.JS', 'assets/view.mjs', 'assets/preview.js.map', 'data/.env.local')) {
        New-ReleasePackFixture -Path $pack -Entries @{$path = $utf8.GetBytes('development fixture')}
        Expect-Rejection 'Unexpected source, development file or invalid path'
    }
    New-ReleasePackFixture -Path $pack -Entries @{'scripts/game.GDC' = $utf8.GetBytes('extends Node')}
    Expect-Rejection 'Missing GDScript token header'
    $tokenHeader = $utf8.GetBytes('GDSC-without-a-compressed-frame')
    New-ReleasePackFixture -Path $pack -Entries @{'scripts/game.gdc' = $tokenHeader}
    Expect-Rejection 'Expected compressed GDScript tokens'
    New-ReleasePackFixture -Path $pack -Omit 'scripts/game.gd.remap'
    Expect-Rejection 'unmatched script remaps'
    New-ReleasePackFixture -Path $pack -Omit 'scripts/game.gdc'
    Expect-Rejection 'unmatched script remaps'
    New-ReleasePackFixture -Path $pack -Entries @{'scripts/game.gd.remap' = $utf8.GetBytes('wrong mapping')}
    Expect-Rejection 'Invalid script remap target'
    New-ReleasePackFixture -Path $pack -Omit 'scenes/main.tscn.remap'
    Expect-Rejection 'Missing release project entry'
    $key = [byte[]]::new(32)
    $otherKey = [byte[]]::new(32)
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    $random.GetBytes($key)
    $random.GetBytes($otherKey)
    $random.Dispose()
    $options = @{EncryptionKey = $key}
    Expect-Rejection 'encryption flags' $options
    # Exercise multiple streaming chunks, a partial final AES block, and an empty entry.
    New-ReleasePackFixture -Path $pack -EncryptionKey $key -Entries @{
        'data/fixture.json' = [byte[]]::new(262171)
        'assets/empty.bin' = [byte[]]::new(0)
    }
    $null = & $check -PackPath $pack @options
    $checks++
    Expect-Rejection 'encryption flags'
    Expect-Rejection 'does not match the checksum' @{EncryptionKey = $otherKey}
    # Damage the first payload's ciphertext, leaving its encrypted directory intact.
    $bytes = [IO.File]::ReadAllBytes($pack)
    $bytes[112 + 40] = $bytes[112 + 40] -bxor 1
    [IO.File]::WriteAllBytes($pack, $bytes)
    Expect-Rejection 'does not match the checksum' $options
    New-ReleasePackFixture -Path $pack -EncryptionKey $key -UnencryptedEntry 'scripts/game.gdc'
    Expect-Rejection 'Invalid PCK entry bounds or flags' $options
    New-ReleasePackFixture -Path $pack -EncryptionKey $key -Entries @{'scripts/game.GD' = $utf8.GetBytes('development fixture')}
    Expect-Rejection 'Unexpected source, development file or invalid path' $options
    New-ReleasePackFixture -Path $pack -EncryptionKey $key -Entries @{'scripts/game.gdc' = $tokenHeader}
    Expect-Rejection 'Expected compressed GDScript tokens' $options
    Expect-Rejection 'nonzero 256-bit PCK audit key' @{EncryptionKey = [byte[]]::new(32)}
    Write-Output "[release_pack] PASS ($checks checks)"
} finally {
    Remove-Item -LiteralPath $pack
}
