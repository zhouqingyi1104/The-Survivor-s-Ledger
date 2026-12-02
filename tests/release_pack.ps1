# Targeted regressions for the standalone release PCK content gate. No engine needed.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'fixtures/release_pack.ps1')
$check = Join-Path $PSScriptRoot '../tools/assert_release_pack.ps1'
$pack = [IO.Path]::GetTempFileName()
$utf8 = [Text.Encoding]::UTF8
$checks = 0
function Expect-Rejection([string]$Message) {
    try { $null = & $check -PackPath $pack }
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
    Write-Output "[release_pack] PASS ($checks checks)"
} finally {
    Remove-Item -LiteralPath $pack
}
