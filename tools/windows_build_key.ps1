# Windows DPAPI protects the build key for the current user. Requires windows_templates.ps1.
function Get-LedgerBuildKey {
    param([Parameter(Mandatory = $true)][string]$KeyFile, [switch]$Create)
    Add-Type -AssemblyName System.Security
    $path = [IO.Path]::GetFullPath($KeyFile)
    Assert-LedgerPlainPath $path
    if ($Create -and -not [IO.File]::Exists($path)) {
        $parent = [IO.Path]::GetDirectoryName($path)
        $null = [IO.Directory]::CreateDirectory($parent)
        $temp = Join-Path $parent ([guid]::NewGuid().ToString('N') + '.dpapi.tmp')
        $random = [Security.Cryptography.RandomNumberGenerator]::Create()
        $bytes = New-Object byte[] 32
        try {
            $random.GetBytes($bytes)
            $encrypted = [Security.Cryptography.ProtectedData]::Protect($bytes, $null, 'CurrentUser')
            [IO.File]::WriteAllBytes($temp, $encrypted)
            try { [IO.File]::Move($temp, $path) }
            catch [IO.IOException] { if (-not [IO.File]::Exists($path)) { throw } }
        } finally {
            [Array]::Clear($bytes, 0, $bytes.Length)
            $random.Dispose()
            if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
        }
    }
    if (-not [IO.File]::Exists($path)) { throw 'Missing Windows build key. Build the encrypted template first.' }
    $key = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($path), $null, 'CurrentUser')
    if ($key.Length -ne 32) { throw 'Invalid Windows build key length.' }
    return ,$key
}

function Get-LedgerKeyId {
    param([Parameter(Mandatory = $true)][byte[]]$Key)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Key)).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
