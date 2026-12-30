# Godot 4.7.2 ShaderRD cache, generated in a fresh export directory. No user or driver cache.
# Only consume entries in the compiler's own file_cache index, never enumerate player files.
function Get-LedgerShaderInventory([string]$Directory) {
    Assert-LedgerPlainPath $Directory
    $root = (Get-Item -LiteralPath $Directory -Force).FullName
    $list = Join-Path $root 'file_cache'
    Assert-LedgerPlainPath $list
    if ((Get-Item -LiteralPath $list).Length -gt 1MB) { throw 'Shader index too large.' }
    $rows = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $total = 0L
    foreach ($line in [IO.File]::ReadAllLines($list, [Text.UTF8Encoding]::new($false, $true))) {
        if ($line -cnotmatch '^[A-Za-z][A-Za-z0-9]{0,80}ShaderRD/[a-f0-9]{64}/[a-f0-9]{40}\.vulkan\.cache\z') {
            throw 'Invalid Vulkan shader path in the fresh export.'
        }
        $path = Join-Path $root $line
        Assert-LedgerPlainPath $path
        $file = Get-Item -LiteralPath $path -Force
        $total += $file.Length
        if ($file.PSIsContainer -or $file.Length -lt 36 -or $file.Length -gt 4MB -or $total -gt 192MB -or $rows.Count -ge 1024) {
            throw 'Unexpected Vulkan shader size or count.'
        }
        $key = '.godot/shader_cache/' + $line
        $rows.Add($key, (Get-LedgerFileRecord $path $key))
    }
    if (-not $rows.Count) { throw 'No Vulkan shaders compiled.' }
    return ,$rows
}

function Assert-LedgerShaderBytes([byte[]]$Bytes, $Expected) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $actual = [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
    if ($actual -cne $Expected.sha256 -or $Bytes.Length -ne $Expected.size_bytes) { throw 'Shader differs from fresh export.' }
    # GDSC v4 with a bounded vector of optional GRSC v2 SPIR-V containers.
    $reader = [IO.BinaryReader]::new([IO.MemoryStream]::new($Bytes, $false))
    try {
        if ($reader.ReadUInt32() -ne 0x43534447 -or $reader.ReadUInt32() -ne 4) { throw 'Invalid shader cache header.' }
        $count = $reader.ReadUInt32()
        if (-not $count -or $count -gt 256) { throw 'Invalid shader variant count.' }
        $compiled = 0
        for ($v = 0; $v -lt $count; $v++) {
            $length = $reader.ReadUInt32()
            if ($length -eq 0) { continue }
            $end = $reader.BaseStream.Position + $length
            if ($length -le 20 -or $end -gt $Bytes.Length -or
                $reader.ReadUInt32() -ne 0x43535247 -or $reader.ReadUInt32() -ne 2 -or
                $reader.ReadUInt32() -ne 0x43565053 -or $reader.ReadUInt32() -ne 1 -or $reader.ReadUInt32() -eq 0) {
                throw 'Invalid Godot Vulkan shader container.'
            }
            $compiled++
            $reader.BaseStream.Position = $end
        }
        if (-not $compiled -or $reader.BaseStream.Position -ne $Bytes.Length) { throw 'Invalid shader data length.' }
    } finally { $reader.Dispose() }
}
