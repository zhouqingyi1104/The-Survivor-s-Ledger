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
    # Only the matching output of this clean Windows export can extend the inventory.
    $shaderDir = Join-Path ([IO.Path]::GetDirectoryName($pack)) ('ledger-shaders-' + [Guid]::NewGuid().ToString('N'))
    $shaderPath = 'SceneForwardClusteredShaderRD/' + ('b' * 64) + '/' + ('a' * 40) + '.vulkan.cache'
    $shaderName = '.godot/shader_cache/' + $shaderPath
    $shaderFile = Join-Path $shaderDir $shaderPath
    $list = Join-Path $shaderDir 'file_cache'
    $cache = @{ EncryptionKey = $key; OpeningCache = $shaderDir }
    $folder = [IO.Path]::GetDirectoryName($shaderFile)
    if (Test-Path -LiteralPath $shaderDir) { throw 'Expected a new shader fixture directory.' }
    $null = [IO.Directory]::CreateDirectory($folder)
    try {
        $fixture = [IO.MemoryStream]::new()
        $writer = [IO.BinaryWriter]::new($fixture)
        try {
            foreach ($word in @(0x43534447, 4, 2, 0, 24, 0x43535247, 2, 0x43565053, 1, 1, 1)) { $writer.Write([uint32]$word) }
            $shader = $fixture.ToArray()
        } finally { $writer.Dispose() }
        $palette = 'scenes/OpeningPalette.scn'
        $entries = @{ $shaderName = $shader; $palette = $utf8.GetBytes('palette') }
        [IO.File]::WriteAllBytes($shaderFile, $shader)
        [IO.File]::WriteAllText($list, $shaderPath)
        New-ReleasePackFixture -Path $pack -EncryptionKey $key -Entries $entries
        Expect-Rejection 'Unexpected source' $options
        Expect-Rejection 'require an encrypted release' @{ OpeningCache = $shaderDir }
        $null = & $check -PackPath $pack @cache
        $checks++
        [IO.File]::WriteAllText($list, '../' + $shaderPath)
        Expect-Rejection 'Invalid Vulkan shader path' $cache
        [IO.File]::WriteAllText($list, $shaderPath)
        New-ReleasePackFixture -Path $pack -EncryptionKey $key -Entries $entries -Omit $shaderName
        Expect-Rejection 'Missing compiled shader' $cache
        New-ReleasePackFixture -Path $pack -EncryptionKey $key -Entries $entries -Omit $palette
        Expect-Rejection 'Missing opening palette' $cache
        New-ReleasePackFixture -Path $pack -EncryptionKey $key -Entries $entries -UnencryptedEntry $shaderName
        Expect-Rejection 'Invalid PCK entry bounds or flags' $cache
        $shader[28] = 0
        New-ReleasePackFixture -Path $pack -EncryptionKey $key -Entries $entries
        Expect-Rejection 'Shader differs from fresh export' $cache
        [IO.File]::WriteAllBytes($shaderFile, $shader)
        Expect-Rejection 'Invalid Godot Vulkan shader container' $cache
    } finally {
        foreach ($owned in @($shaderFile, $list)) {
            if (Test-Path -LiteralPath $owned -PathType Leaf) { Remove-Item -LiteralPath $owned -Force }
        }
        [IO.Directory]::Delete($folder)
        [IO.Directory]::Delete([IO.Path]::GetDirectoryName($folder))
        [IO.Directory]::Delete($shaderDir)
    }
    Write-Output "[release_pack] PASS ($checks checks)"
} finally {
    Remove-Item -LiteralPath $pack
}
