# A synthetic standalone PCK v4 for export-content tests. The gameplay resources are placeholders.
function New-ReleasePackFixture {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [System.Collections.IDictionary]$Entries = @{},
        [string[]]$Omit = @()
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
    $md5 = [Security.Cryptography.MD5]::Create()
    try {
        $writer.Write($utf8.GetBytes('GDPC'))
        foreach ($value in @(4, 4, 7, 2, 2)) { $writer.Write([uint32]$value) }
        $fileBase = 112
        $writer.Write([uint64]$fileBase)
        $writer.Write([uint64]0) # Directory offset filled below.
        $writer.Write([byte[]]::new($fileBase - $stream.Position))
        $offsets = @{}
        foreach ($name in $files.Keys) {
            $offsets[$name] = $stream.Position - $fileBase
            $writer.Write([byte[]]$files[$name])
            $writer.Write([byte[]]::new((16 - $stream.Position % 16) % 16))
        }
        $directory = $stream.Position
        $writer.Write([uint32]$files.Count)
        foreach ($name in $files.Keys) {
            $pathBytes = $utf8.GetBytes($name)
            $pad = (4 - $pathBytes.Length % 4) % 4
            $writer.Write([uint32]($pathBytes.Length + $pad))
            $writer.Write($pathBytes)
            $writer.Write([byte[]]::new($pad))
            $writer.Write([uint64]$offsets[$name])
            $writer.Write([uint64]$files[$name].Length)
            $writer.Write($md5.ComputeHash([byte[]]$files[$name]))
            $writer.Write([uint32]0)
        }
        $stream.Position = 32
        $writer.Write([uint64]$directory)
    } finally {
        $md5.Dispose()
        $writer.Dispose()
    }
}
