# Windows PowerShell 5 compatible. Godot reads its export key from the child environment.
function Invoke-LedgerEncryptedExport {
    param(
        [Parameter(Mandatory = $true)][string]$Editor,
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$Preset,
        [Parameter(Mandatory = $true)][string]$OutputPath,
        [Parameter(Mandatory = $true)][byte[]]$EncryptionKey,
        [switch]$PackOnly,
        [switch]$BakeOpening
    )
    if ($EncryptionKey.Length -ne 32 -or -not ($EncryptionKey -ne 0)) { throw 'A nonzero 256-bit PCK export key is required.' }
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = (Get-Item -LiteralPath $Editor).FullName
    $info.WorkingDirectory = (Get-Item -LiteralPath $ProjectRoot).FullName
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $action = if ($PackOnly) { '--export-pack' } else { '--export-release' }
    $arguments = @('--headless')
    if ($BakeOpening) {
        if ($PackOnly -or $Preset -cne 'Windows Desktop') { throw 'Only the Windows player release can bake the opening.' }
        $info.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
        $arguments = @('--audio-driver', 'Dummy', '--windowed', '--position', '24000,23000',
            '--rendering-method', 'forward_plus', '--rendering-driver', 'vulkan')
    }
    $arguments += @('--path', $info.WorkingDirectory, $action, $Preset, [IO.Path]::GetFullPath($OutputPath))
    $info.Arguments = ($arguments | ForEach-Object { '"' + ($_ -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"' }) -join ' '
    $process = $null
    try {
        $info.EnvironmentVariables['GODOT_SCRIPT_ENCRYPTION_KEY'] = [BitConverter]::ToString($EncryptionKey).Replace('-', '')
        $process = [Diagnostics.Process]::Start($info)
        $process.WaitForExit()
        return $process.ExitCode
    } finally {
        $info.EnvironmentVariables.Remove('GODOT_SCRIPT_ENCRYPTION_KEY')
        if ($process) { $process.Dispose() }
    }
}

# A Godot 4.7.2 FileAccessEncrypted block is MD5 + uint64 length + IV + padded AES-256-CFB128.
# Stream and verify the entire block. Retain only the directory, or the bytes needed by a script check.
function Read-LedgerEncryptedBlock {
    param(
        [IO.BinaryReader]$Reader, [long]$End, [byte[]]$Key,
        [long]$ExpectedSize = -1, [byte[]]$ExpectedHash, [int]$Keep = 0
    )
    if ($End - $Reader.BaseStream.Position -lt 40) { throw 'Truncated encrypted PCK header.' }
    $digest = $Reader.ReadBytes(16)
    $length = $Reader.ReadUInt64()
    $iv = $Reader.ReadBytes(16)
    $available = $End - $Reader.BaseStream.Position
    if ($length -gt $available -or ($ExpectedSize -ge 0 -and $length -ne $ExpectedSize)) { throw 'Invalid encrypted PCK block length.' }
    $cipherLength = [long]$length + (16 - $length % 16) % 16
    if ($cipherLength -gt $available) { throw 'Truncated encrypted PCK content.' }
    if ($ExpectedHash -and [BitConverter]::ToString($ExpectedHash) -cne [BitConverter]::ToString($digest)) { throw 'PCK entry checksum does not match its directory.' }
    if ($Keep -lt 0) { $Keep = [int]$length }
    $result = [byte[]]::new([Math]::Min([long]$Keep, [long]$length))
    $chunk = [byte[]]::new([Math]::Min([long]131072, $cipherLength))
    $decoded = [byte[]]::new($chunk.Length)
    # The WinPS5 AES CSP only supports CFB8. Rijndael with 128-bit blocks is AES and supports CFB128.
    $aes = [Security.Cryptography.RijndaelManaged]::new()
    $md5 = [Security.Cryptography.MD5]::Create()
    $transform = $null
    try {
        $aes.BlockSize = 128
        $aes.Mode = [Security.Cryptography.CipherMode]::CFB
        $aes.FeedbackSize = 128
        $aes.Padding = [Security.Cryptography.PaddingMode]::None
        $transform = $aes.CreateDecryptor($Key, $iv)
        for ($position = [long]0; $position -lt $cipherLength; $position += $size) {
            $size = [int][Math]::Min([long]$chunk.Length, $cipherLength - $position)
            $read = 0
            while ($read -lt $size) {
                $n = $Reader.Read($chunk, $read, $size - $read)
                if ($n -eq 0) { throw 'Truncated encrypted PCK content.' }
                $read += $n
            }
            if ($transform.TransformBlock($chunk, 0, $size, $decoded, 0) -ne $size) { throw 'Incomplete PCK cipher block.' }
            $plainSize = [int][Math]::Min([long]$size, [long]$length - $position)
            $null = $md5.TransformBlock($decoded, 0, $plainSize, $decoded, 0)
            if ($position -lt $result.Length) {
                [Array]::Copy($decoded, 0, $result, $position, [Math]::Min([long]$plainSize, $result.Length - $position))
            }
        }
        $null = $transform.TransformFinalBlock([byte[]]::new(0), 0, 0)
        $null = $md5.TransformFinalBlock([byte[]]::new(0), 0, 0)
        if ([BitConverter]::ToString($md5.Hash) -cne [BitConverter]::ToString($digest)) { throw 'Encrypted PCK content or key does not match the checksum.' }
        return ,$result
    } finally {
        if ($transform) { $transform.Dispose() }
        $aes.Dispose()
        $md5.Dispose()
        [Array]::Clear($decoded, 0, $decoded.Length)
    }
}
