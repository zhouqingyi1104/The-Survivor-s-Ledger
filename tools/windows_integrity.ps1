# Requires windows_templates.ps1. Call only on the exporter's fresh staging directory.
function Install-LedgerIntegrityLauncher {
    param(
        [Parameter(Mandatory = $true)][string]$Stage,
        [Parameter(Mandatory = $true)][string]$GameName
    )
    $stagePath = (Resolve-Path -LiteralPath $Stage -ErrorAction Stop).ProviderPath
    Assert-LedgerPlainPath $stagePath
    if ([string]::IsNullOrWhiteSpace($GameName) -or $GameName.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) {
        throw 'Invalid game executable name.'
    }
    $csc = Join-Path ([Environment]::GetFolderPath('Windows')) 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
    if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) { throw 'The Windows x64 .NET Framework 4 compiler is required to build the release launcher.' }
    $executableName = $GameName + '.exe'
    $executable = Join-Path $stagePath $executableName
    Assert-LedgerX64Pe $executable
    if (-not (Test-Path -LiteralPath (Join-Path $stagePath ($GameName + '.pck')) -PathType Leaf)) { throw 'Missing separate release PCK.' }
    $runtime = Join-Path $stagePath 'runtime'
    foreach ($reserved in @('runtime', 'override.cfg', 'project.godot', 'project.binary', 'package-provenance.json')) {
        if (Test-Path -LiteralPath (Join-Path $stagePath $reserved)) { throw "Unexpected release staging entry: $reserved" }
    }

    $exportFiles = @(Get-ChildItem -LiteralPath $stagePath -Force)
    $inventory = @($executableName) + @(Get-LedgerPackageFiles $stagePath | ForEach-Object { $_.sha256 + ' ' + $_.path })
    $work = Join-Path $stagePath ('.launcher-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    $inventoryPath = Join-Path $work 'runtime.txt'
    $resourcePath = Join-Path $work 'game.res'
    $launcherPath = Join-Path $work 'launcher.exe'
    try {
        [IO.File]::WriteAllLines($inventoryPath, [string[]]$inventory, [Text.UTF8Encoding]::new($false))
        if (-not ('LedgerLauncherResources' -as [type])) {
            Add-Type -Path (Join-Path $PSScriptRoot 'windows_launcher_resources.cs') -ErrorAction Stop
        }
        [LedgerLauncherResources]::Export($executable, $resourcePath)
        $source = Join-Path $PSScriptRoot 'windows_launcher.cs'
        $crossing = Join-Path $PSScriptRoot 'windows_crossing.cs'
        Push-Location -LiteralPath $work
        try {
            & $csc /nologo /optimize+ /debug- /target:winexe /platform:x64 /codepage:65001 /r:System.Windows.Forms.dll /r:System.Drawing.dll /resource:runtime.txt,ledger.runtime /win32res:game.res /out:launcher.exe $source $crossing
        } finally { Pop-Location }
        if ($LASTEXITCODE -ne 0) { throw "Could not compile Windows integrity launcher: $LASTEXITCODE" }
        Assert-LedgerX64Pe $launcherPath

        New-Item -ItemType Directory -Path $runtime | Out-Null
        foreach ($item in $exportFiles) {
            # Each source is an immediate child enumerated before creating runtime/work.
            if ([IO.Path]::GetDirectoryName($item.FullName) -ne $stagePath) {
                throw 'Export input escaped its staging directory.'
            }
            Move-Item -LiteralPath $item.FullName -Destination $runtime -ErrorAction Stop
        }
        Move-Item -LiteralPath $launcherPath -Destination $executable -ErrorAction Stop
    } finally {
        foreach ($path in @($inventoryPath, $resourcePath, $launcherPath)) {
            if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force }
        }
        [IO.Directory]::Delete($work)
    }
}
