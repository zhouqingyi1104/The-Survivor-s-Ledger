param(
    [Parameter(Mandatory = $true)][string]$PackageDir,
    [ValidateSet('headless', 'visual', 'integrity', 'journey', 'onboarding')][string]$Only = 'headless'
)
# Windows PowerShell 5 compatible. No download, export, or production package write.
# Content probes use an adjacent override on a QA copy. Integrity runs the player launcher.
$ErrorActionPreference = 'Stop'
if ([Environment]::OSVersion.Platform -ne 'Win32NT') { throw 'This probe requires Windows.' }
. (Join-Path $PSScriptRoot 'windows_templates.ps1')
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
Assert-LedgerPlainPath $PackageDir
$source = (Resolve-Path -LiteralPath $PackageDir).ProviderPath
if (-not (Test-Path -LiteralPath $source -PathType Container)) { throw 'PackageDir must be a directory.' }
function Assert-NoPackageOverride([string]$Base) {
    foreach ($relative in @('override.cfg', 'runtime/override.cfg')) {
        if (Test-Path -LiteralPath (Join-Path $Base $relative)) { throw "Package contains an unexpected $relative." }
    }
}
Assert-NoPackageOverride $source
$manifestPath = Join-Path $source 'package-provenance.json'
Assert-LedgerPlainPath $manifestPath
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($manifest.schema_version -ne 1 -or $manifest.mode -cne 'release' -or $manifest.engine.version -cne '4.7.2.stable' -or $manifest.source_commit -notmatch '^[a-f0-9]{40}$') { throw 'Expected clean Godot 4.7.2 release provenance.' }
$records = @($manifest.files)
if ($records.Count -eq 0) { throw 'Empty package provenance file inventory.' }
$seen = @{}
foreach ($record in $records) {
    $relative = [string]$record.path
    $parts = $relative.Split('/')
    if (-not $relative -or $relative.Contains('\') -or $relative.Contains(':') -or [IO.Path]::IsPathRooted($relative) -or @($parts | Where-Object { $_ -in @('', '.', '..', 'Memory.md', 'override.cfg', 'package-provenance.json') -or $_ -like '.env*' }).Count) { throw 'Unsafe or non-package path in provenance.' }
    if ($seen.ContainsKey($relative) -or [string]$record.sha256 -notmatch '^[a-fA-F0-9]{64}$' -or [long]$record.size_bytes -le 0) { throw 'Invalid or duplicate package file record.' }
    $seen[$relative] = $true
}
$playerExe = '劫余录.exe'
$packName = '劫余录.pck'
$protected = $seen.ContainsKey("runtime/$playerExe")
$engineRelative = if ($protected) { "runtime/$playerExe" } else { $playerExe }
$packRelative = if ($protected) { "runtime/$packName" } else { $packName }
$expectedBinaries = @($playerExe, $packRelative)
if ($protected) { $expectedBinaries += $engineRelative }
$binaries = @($records | Where-Object { [IO.Path]::GetExtension($_.path) -in @('.exe', '.pck') })
if ($binaries.Count -ne $expectedBinaries.Count -or @($binaries | Where-Object { $_.path -cnotin $expectedBinaries }).Count) {
    throw 'Unexpected release executable/PCK layout.'
}
if ($Only -eq 'integrity' -and -not $protected) { throw 'Integrity mode requires the protected launcher and runtime layout.' }
$records += [pscustomobject]@{ path = 'package-provenance.json'; size_bytes = (Get-Item -LiteralPath $manifestPath).Length; sha256 = (Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash }
function Assert-Record([string]$Base, $Record) {
    $path = [IO.Path]::GetFullPath((Join-Path $Base $Record.path))
    if (-not $path.StartsWith($Base.TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'Package path escapes its directory.' }
    Assert-LedgerPlainPath $path
    if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or (Get-Item -LiteralPath $path).Length -ne [long]$Record.size_bytes -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ine [string]$Record.sha256) { throw ('Package size or SHA256 mismatch: ' + $Record.path) }
}
function Assert-CompleteInventory([string]$Base) {
    # Copying just the manifest entries would silently drop an extra DLL or override from the candidate.
    $Base = $Base.TrimEnd('\', '/')
    $expected = @{}
    foreach ($record in $records) {
        $entry = [IO.Path]::GetFullPath((Join-Path $Base $record.path))
        while ($entry -and $entry -ne $Base) {
            $expected[$entry] = $true
            $entry = [IO.Path]::GetDirectoryName($entry)
        }
    }
    $pending = New-Object 'System.Collections.Generic.Stack[string]'
    $pending.Push($Base)
    while ($pending.Count) {
        foreach ($item in Get-ChildItem -LiteralPath $pending.Pop() -Force) {
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or -not $expected.ContainsKey($item.FullName)) { throw "Unexpected package entry: $($item.FullName)" }
            if ($item.PSIsContainer) { $pending.Push($item.FullName) }
        }
    }
}
foreach ($record in $records) { Assert-Record $source $record }
if ($Only -in @('integrity', 'journey')) { Assert-CompleteInventory $source }
if ($Only -eq 'journey' -and @($records | Where-Object { $_.path -cmatch '^试玩卷/day-\d{3}(-[a-z]+)?\.jyz$' }).Count -ne 52) {
    throw 'Expected 52 packaged chapter saves from -WithFirstClear.'
}
$qaBase = Join-Path $repo 'build/c2-qa'
Assert-LedgerPlainPath $qaBase
$run = [IO.Path]::GetFullPath((Join-Path $qaBase ([guid]::NewGuid().ToString('N'))))
if (-not $run.StartsWith([IO.Path]::GetFullPath($qaBase).TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'QA output escapes build/c2-qa.' }
$copy = Join-Path $run 'package'
$userRoot = Join-Path $run 'user'
New-Item -ItemType Directory -Path $copy | Out-Null
foreach ($record in $records) {
    $target = Join-Path $copy $record.path
    New-Item -ItemType Directory -Force -Path ([IO.Path]::GetDirectoryName($target)) | Out-Null
    Copy-Item -LiteralPath (Join-Path $source $record.path) -Destination $target
    Assert-Record $copy $record
}
$engineDir = [IO.Path]::GetDirectoryName((Join-Path $copy $engineRelative))
if ($Only -ne 'integrity') {
    $probePath = (Join-Path $repo 'tests/windows_release_probe.gd').Replace('\', '/')
    Assert-LedgerPlainPath $probePath
    if (-not (Test-Path -LiteralPath $probePath -PathType Leaf)) { throw 'External release probe script is missing.' }
    $entryPath = (Join-Path $engineDir 'release-probe-entry.tscn').Replace('\', '/')
    # Godot 4.7.2 ignores a BOM-prefixed first section in override.cfg.
    $godotTextEncoding = New-Object System.Text.UTF8Encoding($false)
    $entryText = @"
[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="$probePath" id="1_probe"]
[node name="ExternalWindowsReleaseProbe" type="Node"]
script = ExtResource("1_probe")
"@
    [IO.File]::WriteAllText($entryPath, $entryText, $godotTextEncoding)
    $overrideText = @"
[application]
run/main_scene="$entryPath"
"@
    [IO.File]::WriteAllText((Join-Path $engineDir 'override.cfg'), $overrideText, $godotTextEncoding)
}
$stdoutPath = Join-Path $run 'stdout.log'
$stderrPath = Join-Path $run 'stderr.log'
function Invoke-ProbeProcess([string]$Exe, [string[]]$Arguments, [string]$OutLog, [string]$ErrorLog) {
    # Start-Process joins ArgumentList on PS5; quote complete tokens for paths with spaces.
    $quoted = @($Arguments | ForEach-Object { '"' + ($_ -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"' }) -join ' '
    $process = Start-Process -FilePath $Exe -WorkingDirectory ([IO.Path]::GetDirectoryName($Exe)) -WindowStyle Hidden -ArgumentList $quoted -RedirectStandardOutput $OutLog -RedirectStandardError $ErrorLog -PassThru
    try {
        $null = $process.Handle
        # Forward+ onboarding includes all three walks. The title click itself has a 60 s limit.
        $timeoutMs = if ($Only -eq 'journey') { 330000 } elseif ($Only -eq 'onboarding') { 150000 } else { 45000 }
        if (-not $process.WaitForExit($timeoutMs)) {
            & taskkill.exe /PID $process.Id /T /F | Out-Null
            throw 'Parent timeout: complete probe result was not received.'
        }
        return $process.ExitCode
    } finally { $process.Dispose() }
}

function Assert-LauncherRefuses([string]$Case) {
    $code = Invoke-ProbeProcess $launcher $refusalArgs (Join-Path $run "$Case.stdout.log") (Join-Path $run "$Case.stderr.log")
    if ($code -ne 65) { throw "Launcher accepted or failed unexpectedly for $Case (exit $code, expected 65)." }
    $integrityChecks[$Case] = $code
}

$integrityChecks = [ordered]@{}
$launcher = Join-Path $copy $playerExe
$refusalArgs = @('--headless', '--quit')
$saved = @{}
foreach ($name in @('APPDATA', 'LOCALAPPDATA', 'HOME', 'USERPROFILE')) { $saved[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }
$exitCode = $null
$failure = ''
try {
    $env:APPDATA = Join-Path $userRoot 'appdata'
    $env:LOCALAPPDATA = Join-Path $userRoot 'localappdata'
    $env:HOME = Join-Path $userRoot 'home'
    $env:USERPROFILE = $env:HOME
    New-Item -ItemType Directory -Force -Path $env:APPDATA, $env:LOCALAPPDATA, $env:HOME | Out-Null
    $windowArgs = @('--rendering-method', 'gl_compatibility', '--resolution', '1280x720', '--windowed')
    if ($Only -eq 'integrity') {
        $shot = Join-Path $run 'title.png'
        $arguments = $windowArgs + @('--', '--demo=title', "--shot=$shot")
        $exitCode = Invoke-ProbeProcess $launcher $arguments $stdoutPath $stderrPath
        if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $shot -PathType Leaf)) { throw "Clean launcher did not render title.png (exit $exitCode)." }
        Add-Type -AssemblyName System.Drawing
        $bitmap = [Drawing.Bitmap]::FromFile($shot)
        try {
            if ($bitmap.Width -ne 1280 -or $bitmap.Height -ne 720) { throw 'Unexpected title screenshot dimensions.' }
            $integrityChecks['title_screenshot'] = $shot
        } finally { $bitmap.Dispose() }

        # The Windows NVIDIA driver can create relative cache folders when common
        # app-data variables are absent. A second normal launch must still succeed.
        foreach ($name in @('ProgramData', 'ALLUSERSPROFILE')) {
            $saved[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
            [Environment]::SetEnvironmentVariable($name, $null, 'Process')
        }
        foreach ($demo in @('explore_pick', 'explore')) {
            $shot = Join-Path $run "$demo.png"
            $arguments = @('--rendering-method', 'forward_plus', '--resolution', '1280x720', '--windowed',
                           '--', "--demo=$demo", "--shot=$shot")
            $code = Invoke-ProbeProcess $launcher $arguments (Join-Path $run "$demo.stdout.log") (Join-Path $run "$demo.stderr.log")
            if ($code -ne 0) { throw "Repeat launch failed for $demo (exit $code)." }
            $bitmap = [Drawing.Bitmap]::FromFile($shot)
            try {
                if ($bitmap.Width -ne 1280 -or $bitmap.Height -ne 720) { throw "Unexpected screenshot dimensions for $demo." }
                $integrityChecks["repeat_$demo"] = $shot
            } finally { $bitmap.Dispose() }
            Assert-CompleteInventory $copy
        }

        $controlExit = Invoke-ProbeProcess $launcher $refusalArgs (Join-Path $run 'control.stdout.log') (Join-Path $run 'control.stderr.log')
        if ($controlExit -ne 0) { throw "Clean launcher rejected the control invocation (exit $controlExit)." }
        $integrityChecks['clean_control'] = $controlExit
        $packPath = Join-Path $copy $packRelative
        $pack = [IO.File]::Open($packPath, 'Open', 'ReadWrite', 'None')
        try {
            $offset = $pack.Length - 1
            $pack.Position = $offset
            $originalByte = $pack.ReadByte()
            $pack.Position = $offset
            $pack.WriteByte($originalByte -bxor 1)
        } finally { $pack.Dispose() }
        try { Assert-LauncherRefuses 'changed-pck' }
        finally {
            $pack = [IO.File]::Open($packPath, 'Open', 'Write', 'None')
            try { $pack.Position = $offset; $pack.WriteByte($originalByte) } finally { $pack.Dispose() }
        }
        Assert-Record $copy ($records | Where-Object { $_.path -ceq $packRelative })
        foreach ($location in @('runtime', 'root')) {
            $dir = if ($location -eq 'runtime') { $engineDir } else { $copy }
            $override = Join-Path $dir 'override.cfg'
            $stream = [IO.File]::Open($override, 'CreateNew', 'Write', 'None')
            $stream.Dispose()
            try { Assert-LauncherRefuses "$location-override" }
            finally { [IO.File]::Delete($override) }
        }
    } else {
        $arguments = if ($Only -eq 'headless') { @('--headless') } else { $windowArgs }
        if ($Only -in @('journey', 'onboarding')) { $arguments = @('--resolution', '1280x720', '--windowed') }
        $arguments = @($arguments) + @('--', "--only=$Only", "--user-root=$userRoot")
        if ($Only -in @('visual', 'journey', 'onboarding')) { $arguments += '--output=' + (Join-Path $run 'shots') }
        if ($Only -eq 'journey') { $arguments += '--preview=' + (Join-Path $copy '试玩卷') }
        $exitCode = Invoke-ProbeProcess (Join-Path $copy $engineRelative) $arguments $stdoutPath $stderrPath
    }
} catch { $failure = $_.Exception.Message }
finally { foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name], 'Process') } }
$stdout = if ((Test-Path -LiteralPath $stdoutPath) -and (Get-Item -LiteralPath $stdoutPath).Length) { Get-Content -LiteralPath $stdoutPath -Raw -Encoding UTF8 } else { '' }
$stderr = if ((Test-Path -LiteralPath $stderrPath) -and (Get-Item -LiteralPath $stderrPath).Length) { Get-Content -LiteralPath $stderrPath -Raw -Encoding UTF8 } else { '' }
$completion = [regex]::Matches($stdout, "(?m)^\[windows_release_probe\] COMPLETE PASS only=$Only checks=[1-9][0-9]*\r?$")
$completed = $exitCode -eq 0 -and ($Only -eq 'integrity' -or $completion.Count -eq 1)
$warnings = @()
$transcripts = [ordered]@{ '' = $stdout + "`n" + $stderr }
if ($Only -eq 'integrity') {
    # Check every successful launch. Refusal cases deliberately print errors and must exit 65.
    foreach ($name in @('explore_pick', 'explore', 'control')) {
        foreach ($stream in @('stdout', 'stderr')) {
            $log = Join-Path $run "$name.$stream.log"
            if (Test-Path -LiteralPath $log -PathType Leaf) {
                $transcripts["$name.$stream.log | "] = Get-Content -LiteralPath $log -Raw -Encoding UTF8
            } elseif (-not $failure) { $failure = "Missing launch log: $name.$stream.log" }
        }
    }
}
foreach ($prefix in $transcripts.Keys) {
    foreach ($line in ($transcripts[$prefix] -split '\r?\n')) {
        $trimmed = $line.Trim()
        # Only these exact engine shutdown ERRORs may accompany a completed exit 0.
        $cleanup = $trimmed -match '^ERROR: (\d+ resources still in use at exit \(run with --verbose for details\)|Texture with GL ID of \d+: leaked \d+ bytes)\.$'
        if ($cleanup -and $completed -and -not $failure) { $warnings += $prefix + $trimmed }
        elseif ($trimmed -match '(?i)SCRIPT ERROR|ParseError|Parse Error|\bERROR:|\bFAIL:') { if (-not $failure) { $failure = $prefix + $trimmed } }
        elseif ($trimmed -match '^WARNING:') { $warnings += $prefix + $trimmed }
    }
}
if (-not $failure -and -not $completed) { $failure = 'Nonzero exit or missing/duplicate complete success marker.' }
try {
    foreach ($record in $records) { Assert-Record $source $record; Assert-Record $copy $record }
    Assert-NoPackageOverride $source
    if ($Only -eq 'integrity') {
        Assert-CompleteInventory $source
        Assert-CompleteInventory $copy
    }
} catch { if (-not $failure) { $failure = $_.Exception.Message } }
$warnings = @($warnings | Select-Object -Unique)
$status = if ($failure) { 'FAIL' } elseif ($warnings.Count) { 'PASS_WITH_WARNINGS' } else { 'PASS' }
[ordered]@{
    schema_version = 1; status = $status; mode = $Only; source_commit = $manifest.source_commit
    package = $source; qa_copy = $copy; user_root = $userRoot; exit_code = $exitCode
    completion = @($completion | ForEach-Object { $_.Value.Trim() }); failure = $failure; warnings = $warnings
    integrity_checks = $integrityChecks
    scope = $(if ($Only -eq 'integrity') { 'Player launcher: title, repeat exploration launches, clean control, logs, byte change and adjacent override rejection.' }
              else { 'Unchanged engine/PCK/resources; QA-copy engine with an external scene and override. No player-launcher checks.' })
    original_and_copy_files = $records; stdout = $stdoutPath; stderr = $stderrPath
} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $run 'results.json') -Encoding UTF8
Write-Output ("$status $Only; evidence: " + (Join-Path $run 'results.json'))
if ($failure) { throw $failure }
