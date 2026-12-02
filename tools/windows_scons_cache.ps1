# SCons includes Value() build inputs in its signature database, including the printable AES key.
# Caller holds the per-source compilation lock. With no database, SCons rebuilds from source.
function Sync-LedgerSConsCache {
    param(
        [Parameter(Mandatory = $true)][string]$Database,
        [Parameter(Mandatory = $true)][string]$SealedFile,
        [Parameter(Mandatory = $true)][ValidateSet('open','seal')][string]$Action
    )
    if ([IO.Path]::GetFileName($Database) -cnotmatch '^\.sconsign[0-9]+\.dblite$') {
        throw 'Expected the pinned Godot build signature database.'
    }
    Assert-LedgerPlainPath $Database
    Assert-LedgerPlainPath $SealedFile
    if ([IO.Path]::GetFullPath($Database) -eq [IO.Path]::GetFullPath($SealedFile)) { throw 'Cache input must differ from output.' }
    if ($Action -eq 'seal') { $from = $Database; $to = $SealedFile }
    else { $from = $SealedFile; $to = $Database }
    if (-not [IO.File]::Exists($from)) { return }
    Add-Type -AssemblyName System.Security
    $temp = $to + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    $inputBytes = $null
    $outputBytes = $null
    try {
        $inputBytes = [IO.File]::ReadAllBytes($from)
        if ($Action -eq 'seal') {
            $outputBytes = [Security.Cryptography.ProtectedData]::Protect($inputBytes, $null, 'CurrentUser')
        } else {
            $outputBytes = [Security.Cryptography.ProtectedData]::Unprotect($inputBytes, $null, 'CurrentUser')
        }
        [IO.File]::WriteAllBytes($temp, $outputBytes)
        if ([IO.File]::Exists($to)) { [IO.File]::Replace($temp, $to, [NullString]::Value) }
        else { [IO.File]::Move($temp, $to) }
    } finally {
        if ($null -ne $inputBytes) { [Array]::Clear($inputBytes, 0, $inputBytes.Length) }
        if ($null -ne $outputBytes) { [Array]::Clear($outputBytes, 0, $outputBytes.Length) }
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
        # A sealing error loses at most rebuildable signatures; never retain the exposed key.
        if ($Action -eq 'seal' -and [IO.File]::Exists($Database)) { [IO.File]::Delete($Database) }
    }
}
