# Write the pinned engine's encrypted block format for the small synthetic fixture.
function Write-FixturePackBlock([IO.BinaryWriter]$Writer, [byte[]]$Bytes, [byte[]]$Key) {
    if (-not $Key) { $Writer.Write($Bytes); return }
    $aes = [Security.Cryptography.RijndaelManaged]::new()
    $md5 = [Security.Cryptography.MD5]::Create()
    $encoder = $null
    try {
        $aes.Mode = [Security.Cryptography.CipherMode]::CFB
        $aes.FeedbackSize = 128
        $aes.Padding = [Security.Cryptography.PaddingMode]::Zeros
        $encoder = $aes.CreateEncryptor($Key, $aes.IV)
        $Writer.Write($md5.ComputeHash($Bytes))
        $Writer.Write([uint64]$Bytes.Length)
        $Writer.Write($aes.IV)
        $Writer.Write($encoder.TransformFinalBlock($Bytes, 0, $Bytes.Length))
    } finally {
        if ($encoder) { $encoder.Dispose() }
        $md5.Dispose()
        $aes.Dispose()
    }
}

# A synthetic standalone PCK v4 for export-content tests. The gameplay resources are placeholders.
function New-ReleasePackFixture {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [System.Collections.IDictionary]$Entries = @{},
        [string[]]$Omit = @(),
        [byte[]]$EncryptionKey,
        [string]$UnencryptedEntry = ''
    )
    $utf8 = [Text.UTF8Encoding]::new($false)
    $files = [ordered]@{
        'project.binary' = $utf8.GetBytes('fixture')
        'scenes/main.tscn.remap' = $utf8.GetBytes('fixture')
        'scripts/game.gd.remap' = $utf8.GetBytes("[remap]`n`npath=`"res://scripts/game.gdc`"`n")
        # Output of the pinned Godot exporter for the one-line script "extends Node".
        'scripts/game.gdc' = [Convert]::FromBase64String('R0RTQ2UAAAA0AAAAKLUv/SA0jQEApAIBAAIAAAAEAAAA+La2ttm2trbStra207a2trsAAAABAAAAggAAAAEAAAABABvAAg==')
    }
    foreach ($name in $Entries.Keys) { $files[$name] = $Entries[$name] }
    foreach ($name in $Omit) { $files.Remove($name) }
    $stream = [IO.File]::Create($Path)
    $writer = [IO.BinaryWriter]::new($stream)
    $table = [IO.BinaryWriter]::new([IO.MemoryStream]::new())
    $md5 = [Security.Cryptography.MD5]::Create()
    try {
        $writer.Write($utf8.GetBytes('GDPC'))
        foreach ($value in @(4, 4, 7, 2)) { $writer.Write([uint32]$value) }
        $writer.Write([uint32](2 + [int][bool]$EncryptionKey))
        $fileBase = 112
        $writer.Write([uint64]$fileBase)
        $writer.Write([uint64]0) # Directory offset filled below.
        $writer.Write([byte[]]::new($fileBase - $stream.Position))
        $offsets = @{}
        foreach ($name in $files.Keys) {
            $offsets[$name] = $stream.Position - $fileBase
            if ($name -ceq $UnencryptedEntry) { $writer.Write([byte[]]$files[$name]) }
            else { Write-FixturePackBlock $writer $files[$name] $EncryptionKey }
            $writer.Write([byte[]]::new((16 - $stream.Position % 16) % 16))
        }
        $directory = $stream.Position
        $writer.Write([uint32]$files.Count)
        foreach ($name in $files.Keys) {
            $pathBytes = $utf8.GetBytes($name)
            $pad = (4 - $pathBytes.Length % 4) % 4
            $table.Write([uint32]($pathBytes.Length + $pad))
            $table.Write($pathBytes)
            $table.Write([byte[]]::new($pad))
            $table.Write([uint64]$offsets[$name])
            $table.Write([uint64]$files[$name].Length)
            $table.Write($md5.ComputeHash([byte[]]$files[$name]))
            $table.Write([uint32]($EncryptionKey -and $name -cne $UnencryptedEntry))
        }
        Write-FixturePackBlock $writer $table.BaseStream.ToArray() $EncryptionKey
        $stream.Position = 32
        $writer.Write([uint64]$directory)
    } finally {
        $md5.Dispose()
        $table.Dispose()
        $writer.Dispose()
    }
}
