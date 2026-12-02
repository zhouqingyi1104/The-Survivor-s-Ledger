# Inspect the standalone Windows release PCK in place. Never mount or execute its contents.
param([Parameter(Mandatory = $true)][string]$PackPath)
$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$stream = [IO.File]::OpenRead((Get-Item -LiteralPath $PackPath).FullName)
$reader = [IO.BinaryReader]::new($stream)
try {
    # Godot 4.7.2 writes a v4 directory after the data, with offsets relative to fileBase.
    if ($reader.ReadUInt32() -ne 0x43504447 -or $reader.ReadUInt32() -ne 4) { throw 'Expected a standalone Godot v4 PCK.' }
    $version = '{0}.{1}.{2}' -f $reader.ReadUInt32(), $reader.ReadUInt32(), $reader.ReadUInt32()
    if ($version -ne '4.7.2' -or $reader.ReadUInt32() -ne 2) { throw 'Unsupported release PCK version or flags.' }
    $fileBase = $reader.ReadUInt64()
    $directory = $reader.ReadUInt64()
    if ($fileBase -lt 104 -or $fileBase -gt $directory -or $directory -gt $stream.Length - 4) { throw 'Invalid PCK directory offset.' }
    $stream.Position = $directory
    $count = $reader.ReadUInt32()
    if ($count -eq 0 -or $count -gt ($stream.Length - $stream.Position) / 44) { throw 'Invalid PCK directory size.' }
    $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $scripts = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $remaps = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    for ($i = 0; $i -lt $count; $i++) {
        $length = $reader.ReadUInt32()
        if ($length -lt 1 -or $length -gt 32768 -or $length -gt $stream.Length - $stream.Position - 36) { throw 'Invalid PCK entry name length.' }
        $name = $utf8.GetString($reader.ReadBytes($length)).TrimEnd([char]0)
        $allowedRoot = $name -cmatch '^(assets|data|scenes|scripts)/|^\.godot/(imported/|exported/|global_script_class_cache\.cfg$|uid_cache\.bin$)|^(project\.binary|icudt_godot\.dat)$'
        $developmentFile = $name -match '(^|/)(\.env[^/]*|override\.cfg|project\.godot)$|\.(gd|tscn|tres|pdb|debugsymbols(?:\.zip)?|map|cs|c|cpp|h|hpp|py|js|mjs|ts|ps1|psm1|sh|bat|cmd|pfx|p12|key|pem)$'
        if (-not $allowedRoot -or $developmentFile -or $name -match '(^|/)\.{1,2}(/|$)|//|[\\:\x00-\x1f]' -or -not $names.Add($name)) {
            throw "Unexpected source, development file or invalid path in release PCK: $name"
        }
        $offset = $reader.ReadUInt64()
        $size = $reader.ReadUInt64()
        $stream.Position += 16 # MD5 in the directory; this check concerns export content.
        if ($reader.ReadUInt32() -ne 0 -or $offset -gt $directory - $fileBase -or $size -gt $directory - $fileBase - $offset) {
            throw "Invalid PCK entry bounds or flags: $name"
        }
        $next = $stream.Position
        if ($name.EndsWith('.gdc', [StringComparison]::OrdinalIgnoreCase)) {
            $stream.Position = $fileBase + $offset
            # GDSC, tokenizer format, original length, then the Zstandard frame.
            if ($size -le 16 -or $reader.ReadUInt32() -ne 0x43534447) { throw "Missing GDScript token header: $name" }
            $null = $reader.ReadUInt32()
            if ($reader.ReadUInt32() -eq 0 -or $reader.ReadUInt32() -ne [uint32]4247762216) { throw "Expected compressed GDScript tokens: $name" }
            $null = $scripts.Add($name)
        } elseif ($name.EndsWith('.gd.remap', [StringComparison]::OrdinalIgnoreCase)) {
            $target = $name.Substring(0, $name.Length - '.remap'.Length) + 'c'
            if ($size -gt 32768) { throw "Invalid script remap length: $name" }
            $stream.Position = $fileBase + $offset
            $mapping = $utf8.GetString($reader.ReadBytes([int]$size))
            if ($mapping.Trim() -cnotmatch ('^\[remap\]\s+path="res://' + [regex]::Escape($target) + '"$')) {
                throw "Invalid script remap target: $name"
            }
            $null = $remaps.Add($target)
        }
        $stream.Position = $next
    }
    if ($scripts.Count -eq 0 -or -not $scripts.SetEquals($remaps)) { throw 'Missing compressed scripts or unmatched script remaps in release PCK.' }
    foreach ($required in @('project.binary', 'scenes/main.tscn.remap')) {
        if (-not $names.Contains($required)) { throw "Missing release project entry: $required" }
    }
    Write-Output "Release PCK content PASS ($count files, $($scripts.Count) compressed scripts)."
} finally {
    $reader.Dispose()
}
