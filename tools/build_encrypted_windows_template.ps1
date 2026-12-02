# Build a Windows x64 template from the exact source used by the project's official editor.
# Inputs are project-private caches: the Godot 4.7.2-stable clone, SCons 4.9.1 venv,
# and the current Windows user's DPAPI-protected key.
param(
    [ValidateRange(1, 128)][int]$Jobs = 8,
    [string]$KeyFile = ''
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'windows_templates.ps1')
. (Join-Path $PSScriptRoot 'windows_build_key.ps1')
. (Join-Path $PSScriptRoot 'test_encrypted_windows_template.ps1')
. (Join-Path $PSScriptRoot 'windows_scons_cache.ps1')
$version = '4.7.2.stable'
$commit = 'ed1daf0bf001b61586d9930840f2f1394092c079'
$godot = Join-Path $PSScriptRoot 'godot'
$cache = Join-Path $godot 'encrypted'
$clone = Join-Path $cache 'source'
$source = Join-Path $cache 'compile-source'
$python = Join-Path $godot 'encrypted-venv/Scripts/python.exe'
$parent = Join-Path $cache 'templates'
$destination = Join-Path $parent $version
if (-not $KeyFile) { $KeyFile = Join-Path $cache 'key.dpapi' }
$KeyFile = [IO.Path]::GetFullPath($KeyFile)
$trustFile = $KeyFile + '.template.dpapi'

function Assert-PinnedSource([string]$Tree) {
    Assert-LedgerPlainPath $Tree
    $revision = & git -C $Tree rev-parse --verify 'HEAD^{commit}'
    if ($LASTEXITCODE -ne 0 -or $revision -cne $commit) { throw 'Godot checkout does not match the pinned source commit.' }
    $tag = & git -C $Tree rev-parse --verify 'refs/tags/4.7.2-stable^{commit}'
    if ($LASTEXITCODE -ne 0 -or $tag -cne $commit) { throw 'The Godot 4.7.2-stable tag does not match the official commit.' }
    $changes = & git -C $Tree status --porcelain --untracked-files=normal
    if ($LASTEXITCODE -ne 0 -or $changes -or (Test-Path -LiteralPath (Join-Path $Tree 'custom.py'))) {
        throw 'The Godot compilation worktree has local source or configuration changes.'
    }
}

$outputNames = @('windows_release_x86_64.exe', 'version.txt', 'icudt_godot.dat')
$options = @('platform=windows', 'target=template_release', 'arch=x86_64', 'd3d12=no', 'lto=none', 'debug_symbols=no')
foreach ($path in @($clone, $python, $parent, $KeyFile, $trustFile)) { Assert-LedgerPlainPath $path }
if (-not (Test-Path -LiteralPath $python -PathType Leaf)) { throw 'Missing tools/godot/encrypted-venv with SCons 4.9.1.' }
$sconsVersion = & $python -c 'import SCons; print(SCons.__version__)'
if ($LASTEXITCODE -ne 0 -or $sconsVersion -cne '4.9.1') { throw 'Expected SCons 4.9.1 in the project venv.' }
$pythonVersion = & $python --version
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or -not $vs) { throw 'Windows x64 MSVC build tools are missing.' }
$msvc = [IO.File]::ReadAllText((Join-Path $vs 'VC/Auxiliary/Build/Microsoft.VCToolsVersion.default.txt')).Trim()
$null = [IO.Directory]::CreateDirectory($parent)
$lockPath = Join-Path $cache 'compile.lock'
Assert-LedgerPlainPath $lockPath
$lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
$token = [guid]::NewGuid().ToString('N')
$stage = Join-Path $parent ".$version.staging-$token"
$previous = Join-Path $parent "$version.previous-$token"
$pendingTrust = $trustFile + ".$token.tmp"
$oldTrust = $trustFile + ".previous-$token"
$key = $null
try {
    if (-not (Test-Path -LiteralPath $source)) {
        # Ignore the cached engine sources before checkout to prevent Godot editor import sidecars.
        $ignore = [IO.File]::Open((Join-Path $godot '.gdignore'), 'OpenOrCreate', 'Write', 'Read')
        $ignore.Dispose()
        & git -C $clone worktree add --detach $source $commit
        if ($LASTEXITCODE -ne 0) { throw 'Could not create the pinned Godot compilation worktree.' }
    }
    Assert-PinnedSource $source
    $key = Get-LedgerBuildKey -KeyFile $KeyFile -Create
    if ($key.Length -ne 32) { throw 'Invalid AES key length.' }
    $keyId = Get-LedgerKeyId -Key $key
    $generated = Join-Path $source 'core/script_encryption_key.gen.cpp'
    # Godot names its SCons database after the Python pickle protocol.
    $protocol = & $python -c 'import pickle; print(pickle.HIGHEST_PROTOCOL)'
    if ($LASTEXITCODE -ne 0 -or $protocol -cnotmatch '^\d+$') { throw 'Could not determine the SCons signature file.' }
    $signatureDb = Join-Path $source ".sconsign$protocol.dblite"
    $sealedSignatures = Join-Path $cache "scons-signatures-$protocol.dpapi"
    $built = Join-Path $source 'bin/godot.windows.template_release.x86_64.exe'
    Assert-LedgerPlainPath $generated
    Assert-LedgerPlainPath $built
    $oldKey = $env:SCRIPT_AES256_ENCRYPTION_KEY
    $oldCache = $env:SCONS_CACHE
    Push-Location -LiteralPath $source
    try {
        Sync-LedgerSConsCache -Database $signatureDb -SealedFile $sealedSignatures -Action open
        # The pinned SCons graph uses the key as an explicit input to this generated translation unit.
        # Never put the key on a command line, in the template receipt or in a shared object cache.
        $env:SCONS_CACHE = $null
        $env:SCRIPT_AES256_ENCRYPTION_KEY = [BitConverter]::ToString($key).Replace('-', '')
        # Always link a fresh executable before attesting it; the published template stays intact.
        if ([IO.File]::Exists($built)) { [IO.File]::Delete($built) }
        & $python -m SCons "-j$Jobs" @options
        if ($LASTEXITCODE -ne 0) { throw "SCons template build failed (exit $LASTEXITCODE)." }
        $body = [regex]::Match([IO.File]::ReadAllText($generated), 'script_encryption_key\[32\]\s*=\s*\{([\s\d,]+)\}')
        if (-not $body.Success) { throw 'Could not validate the generated template key input.' }
        $compiledKey = [byte[]]@([regex]::Matches($body.Groups[1].Value, '\d+') | ForEach-Object { [byte]$_.Value })
        try {
            if ($compiledKey.Length -ne 32 -or (Get-LedgerKeyId -Key $compiledKey) -cne $keyId) {
                throw 'SCons generated the template with an unexpected encryption key.'
            }
        } finally { [Array]::Clear($compiledKey, 0, $compiledKey.Length) }
    } finally {
        $env:SCRIPT_AES256_ENCRYPTION_KEY = $oldKey
        $env:SCONS_CACHE = $oldCache
        Pop-Location
        if ([IO.File]::Exists($generated)) { [IO.File]::Delete($generated) }
        Sync-LedgerSConsCache -Database $signatureDb -SealedFile $sealedSignatures -Action seal
    }
    Assert-PinnedSource $source
    Assert-LedgerX64Pe $built
    Test-LedgerEncryptedTemplate $built $key
    $null = [IO.Directory]::CreateDirectory($stage)
    Copy-Item -LiteralPath $built -Destination (Join-Path $stage $outputNames[0])
    [IO.File]::WriteAllText((Join-Path $stage 'version.txt'), $version + [char]10, [Text.Encoding]::ASCII)
    # The ICU image in the pinned source tree is byte-identical to the official template's data.
    $icu = Join-Path $stage 'icudt_godot.dat'
    Copy-Item -LiteralPath (Join-Path $source 'thirdparty/icu4c/icudt_godot.dat') -Destination $icu
    if ((Get-FileHash -LiteralPath $icu -Algorithm SHA256).Hash -ine '64e407b570a21a4b740531a14cd95f0cefc46cef3d8224fd09a0dd386fb7016a') { throw 'Pinned Godot ICU data digest mismatch.' }
    $receipt = [ordered]@{
        schema_version = 1; kind = 'godot-encrypted-template'; version = $version
        source_commit = $commit; source_url = 'https://github.com/godotengine/godot.git'; key_id = $keyId
        toolchain = [ordered]@{ python = $pythonVersion; scons = $sconsVersion; msvc = $msvc }
        arguments = $options
        encrypted_pack_smoke = 'passed'
        files = @($outputNames | ForEach-Object { Get-LedgerFileRecord (Join-Path $stage $_) $_ })
    }
    $receipt | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $stage 'provenance.json') -Encoding UTF8
    Set-LedgerTemplateTrust -TemplatesDir $stage -TrustFile $pendingTrust -ExpectedKeyId $keyId
    $null = Get-VerifiedWindowsTemplates $stage $version $keyId $pendingTrust
    # Stage template and trust together. A failed rebuild never replaces the previous trusted pair.
    $hadPrevious = [IO.Directory]::Exists($destination)
    if ($hadPrevious) { [IO.Directory]::Move($destination, $previous) }
    $installed = $false
    try {
        [IO.Directory]::Move($stage, $destination)
        $installed = $true
        if ([IO.File]::Exists($trustFile)) { [IO.File]::Replace($pendingTrust, $trustFile, $oldTrust) }
        else { [IO.File]::Move($pendingTrust, $trustFile) }
    } catch {
        if ($installed) { [IO.Directory]::Move($destination, $stage) }
        if ($hadPrevious) { [IO.Directory]::Move($previous, $destination) }
        throw
    }
    Write-Output "Trusted Godot $version encrypted Windows x64 release template: $destination"
} finally {
    if ($null -ne $key) { [Array]::Clear($key, 0, $key.Length) }
    if ([IO.File]::Exists($pendingTrust)) { [IO.File]::Delete($pendingTrust) }
    if ([IO.Directory]::Exists($stage)) {
        foreach ($name in $outputNames + @('provenance.json')) { [IO.File]::Delete((Join-Path $stage $name)) }
        [IO.Directory]::Delete($stage)
    }
    $lock.Dispose()
}
