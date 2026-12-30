# Inspect the standalone Windows release PCK in place. Never mount or execute its contents.
param([Parameter(Mandatory = $true)][string]$PackPath, [byte[]]$EncryptionKey, [string]$OpeningCache, [string[]]$Streets)
$ErrorActionPreference = 'Stop'
$encrypted = $PSBoundParameters.ContainsKey('EncryptionKey')
if ($encrypted) {
    if ($EncryptionKey.Length -ne 32 -or -not ($EncryptionKey -ne 0)) { throw 'A nonzero 256-bit PCK audit key is required.' }
    . (Join-Path $PSScriptRoot 'windows_pck_encryption.ps1')
}
# A standard audit never accepts shader cache entries. The optional release path requires
# a second inventory from the same clean Shader Baker invocation, outside the encrypted PCK.
$shaders = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
if ($PSBoundParameters.ContainsKey('OpeningCache')) {
    if (-not $encrypted -or -not $OpeningCache) { throw 'Opening shaders require an encrypted release and a fresh cache.' }
    . (Join-Path $PSScriptRoot 'windows_templates.ps1')
    . (Join-Path $PSScriptRoot 'windows_shaders.ps1')
    $shaders = Get-LedgerShaderInventory $OpeningCache
}
$shaderCount = $shaders.Count
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$stream = [IO.File]::OpenRead((Get-Item -LiteralPath $PackPath).FullName)
$reader = [IO.BinaryReader]::new($stream)
$table = $reader
try {
    # Godot 4.7.2 writes a v4 directory after the data, with offsets relative to fileBase.
    if ($reader.ReadUInt32() -ne 0x43504447 -or $reader.ReadUInt32() -ne 4) { throw 'Expected a standalone Godot v4 PCK.' }
    $version = '{0}.{1}.{2}' -f $reader.ReadUInt32(), $reader.ReadUInt32(), $reader.ReadUInt32()
    $requiredFlags = if ($encrypted) { 3 } else { 2 }
    if ($version -ne '4.7.2' -or $reader.ReadUInt32() -ne $requiredFlags) { throw 'Unsupported release PCK version or encryption flags.' }
    $fileBase = $reader.ReadUInt64()
    $directory = $reader.ReadUInt64()
    if ($fileBase -lt 104 -or $fileBase -gt $directory -or $directory -gt $stream.Length - 4) { throw 'Invalid PCK directory offset.' }
    $stream.Position = $directory
    $count = $reader.ReadUInt32()
    if ($encrypted) {
        $directoryBytes = Read-LedgerEncryptedBlock -Reader $reader -End $stream.Length -Key $EncryptionKey -Keep -1
        if ($stream.Position -ne $stream.Length) { throw 'Unexpected data after the encrypted PCK directory.' }
        $table = [IO.BinaryReader]::new([IO.MemoryStream]::new($directoryBytes, $false))
    }
    if ($count -eq 0 -or $count -gt ($table.BaseStream.Length - $table.BaseStream.Position) / 44) { throw 'Invalid PCK directory size.' }
    $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $scripts = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $remaps = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    for ($i = 0; $i -lt $count; $i++) {
        $length = $table.ReadUInt32()
        if ($length -lt 1 -or $length -gt 32768 -or $length -gt $table.BaseStream.Length - $table.BaseStream.Position - 36) { throw 'Invalid PCK entry name length.' }
        $name = $utf8.GetString($table.ReadBytes($length)).TrimEnd([char]0)
        $allowedRoot = $name -cmatch '^(assets|data|scenes|scripts)/|^\.godot/(imported/|exported/|global_script_class_cache\.cfg$|uid_cache\.bin$)|^(project\.binary|icudt_godot\.dat)$'
        $developmentFile = $name -match '(^|/)(\.env[^/]*|override\.cfg|project\.godot)$|\.(gd|tscn|tres|pdb|debugsymbols(?:\.zip)?|map|cs|c|cpp|h|hpp|py|js|mjs|ts|ps1|psm1|sh|bat|cmd|pfx|p12|key|pem)$'
        $baked = $shaders.ContainsKey($name)
        if ((-not $allowedRoot -and -not $baked) -or $developmentFile -or $name -match '(^|/)\.{1,2}(/|$)|//|[\\:\x00-\x1f]' -or -not $names.Add($name)) {
            throw "Unexpected source, development file or invalid path in release PCK: $name"
        }
        $offset = $table.ReadUInt64()
        $size = $table.ReadUInt64()
        $digest = $table.ReadBytes(16)
        if ($table.ReadUInt32() -ne [int]$encrypted -or $offset -gt $directory - $fileBase -or $size -gt $directory - $fileBase - $offset) {
            throw "Invalid PCK entry bounds or flags: $name"
        }
        $next = $table.BaseStream.Position
        $scriptEntry = $name.EndsWith('.gdc', [StringComparison]::OrdinalIgnoreCase)
        $remapEntry = $name.EndsWith('.gd.remap', [StringComparison]::OrdinalIgnoreCase)
        if ($remapEntry -and $size -gt 32768) { throw "Invalid script remap length: $name" }
        if ($baked -and $size -ne $shaders[$name].size_bytes) { throw 'Shader differs from fresh export.' }
        $prefixSize = if ($baked) { [int]$size } elseif ($scriptEntry) { 16 } elseif ($remapEntry) { [int]$size } else { 0 }
        $stream.Position = $fileBase + $offset
        if ($encrypted) {
            $prefix = Read-LedgerEncryptedBlock -Reader $reader -End $directory -Key $EncryptionKey -ExpectedSize $size -ExpectedHash $digest -Keep $prefixSize
        } elseif ($prefixSize -gt 0) {
            $prefix = $reader.ReadBytes([int][Math]::Min([long]$size, [long]$prefixSize))
        }
        if ($baked) {
            Assert-LedgerShaderBytes $prefix $shaders[$name]
            $null = $shaders.Remove($name)
        } elseif ($scriptEntry) {
            # GDSC, tokenizer format, original length, then the Zstandard frame.
            if ($size -le 16 -or [BitConverter]::ToUInt32($prefix, 0) -ne 0x43534447) { throw "Missing GDScript token header: $name" }
            if ([BitConverter]::ToUInt32($prefix, 8) -eq 0 -or [BitConverter]::ToUInt32($prefix, 12) -ne [uint32]4247762216) { throw "Expected compressed GDScript tokens: $name" }
            $null = $scripts.Add($name)
        } elseif ($remapEntry) {
            $target = $name.Substring(0, $name.Length - '.remap'.Length) + 'c'
            $mapping = $utf8.GetString($prefix)
            if ($mapping.Trim() -cnotmatch ('^\[remap\]\s+path="res://' + [regex]::Escape($target) + '"$')) {
                throw "Invalid script remap target: $name"
            }
            $null = $remaps.Add($target)
        }
        $table.BaseStream.Position = $next
    }
    if ($table.BaseStream.Position -ne $table.BaseStream.Length) { throw 'Unexpected data after the PCK entries.' }
    if ($scripts.Count -eq 0 -or -not $scripts.SetEquals($remaps)) { throw 'Missing compressed scripts or unmatched script remaps in release PCK.' }
    foreach ($required in @('project.binary', 'scenes/main.tscn.remap')) {
        if (-not $names.Contains($required)) { throw "Missing release project entry: $required" }
    }
    if ($shaders.Count) { throw 'Missing compiled shader in release PCK.' }
    if ($shaderCount) {
        if (-not $names.Contains('scenes/OpeningPalette.scn')) { throw 'Missing opening palette.' }
        if ($PSBoundParameters.ContainsKey('Streets')) {
            foreach ($entry in @('Index.scn', 'Cover.res', 'Relief.res', 'TitleSnow.res', 'TitleWall.res', 'road.scn') + $Streets) {
                if (-not $names.Contains('scenes/streets/' + $entry)) { throw "Missing city asset: $entry" }
            }
            Write-Output "City block audit PASS ($($Streets.Count) generated files)."
        }
        Write-Output "Vulkan shader audit PASS ($shaderCount exact compiler outputs)."
    }
    $protection = if ($encrypted) { ', encrypted directory and every file verified' } else { '' }
    Write-Output "Release PCK content PASS ($count files, $($scripts.Count) compressed scripts$protection)."
} finally {
    if ($table -ne $reader) { $table.Dispose() }
    $reader.Dispose()
}
