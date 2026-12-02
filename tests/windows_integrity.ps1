param([ValidateSet('all', 'launch', 'tamper', 'locked', 'arguments')][string]$Case = 'all')
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'tools/windows_templates.ps1')
. (Join-Path $repo 'tools/windows_integrity.ps1')
$base = [IO.Path]::GetFullPath((Join-Path $repo 'build'))
$lab = Join-Path $base ('launcher-test-' + [guid]::NewGuid().ToString('N'))
$stage = Join-Path $lab 'install with space, comma'
$name = [string][char]0x52AB + [char]0x4F59 + [char]0x5F55
$launcher = Join-Path $stage ($name + '.exe')
$runtime = Join-Path $stage 'runtime'
$marker = Join-Path $lab 'args.txt'
$envBefore = $env:LEDGER_TEST_MARKER
$child = $null
$checks = 0
function Check($condition, $message) {
    if (-not $condition) { throw "FAIL: $message" }
    $script:checks++
}
function Start-Game([string]$cmdline) {
    $p = Start-Process -FilePath $launcher -WorkingDirectory $lab -ArgumentList $cmdline -WindowStyle Hidden -PassThru -RedirectStandardError (Join-Path $lab 'stderr.txt')
    $null = $p.Handle
    $p
}
function Expect-Rejection([string]$arguments = '--headless') {
    if (Test-Path -LiteralPath $marker) { Remove-Item -LiteralPath $marker }
    $p = Start-Game $arguments
    try {
        Check ($p.WaitForExit(10000) -and $p.ExitCode -eq 65) 'changed installation accepted or verification hung'
        Check (-not (Test-Path -LiteralPath $marker)) 'game ran despite failed verification'
    } finally { $p.Dispose() }
}
try {
    Assert-LedgerPlainPath $base
    New-Item -ItemType Directory -Path $stage -Force | Out-Null
    $env:LEDGER_TEST_MARKER = $marker
    $source = Join-Path $lab 'engine.cs'
    [IO.File]::WriteAllText($source, @'
using System;
using System.IO;
using System.Reflection;
using System.Threading;
[assembly: AssemblyFileVersion("1.2.3.4")]
class Engine {
    static int Main(string[] args) {
        string marker = Environment.GetEnvironmentVariable("LEDGER_TEST_MARKER");
        File.WriteAllLines(marker, args);
        if (Array.IndexOf(args, "--wait") >= 0) {
            for (int i = 0; i < 200 && !File.Exists(marker + ".done"); i++) Thread.Sleep(50);
        }
        return 23;
    }
}
'@)
    $csc = Join-Path ([Environment]::GetFolderPath('Windows')) 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
    & $csc /nologo /platform:x64 /target:exe "/out:$launcher" $source
    if ($LASTEXITCODE -ne 0) { throw 'Could not build fixture engine.' }
    [IO.File]::WriteAllText((Join-Path $stage ($name + '.pck')), 'correct pack')
    New-Item -ItemType Directory -Path (Join-Path $stage 'assets') | Out-Null
    [IO.File]::WriteAllText((Join-Path $stage 'assets/support.dll'), 'correct sidecar')
    Install-LedgerIntegrityLauncher -Stage $stage -GameName $name
    $pack = Join-Path $runtime ($name + '.pck')
    $engine = Join-Path $runtime ($name + '.exe')
    $sidecar = Join-Path $runtime 'assets/support.dll'

    if ($Case -in @('all', 'launch')) {
        $p = Start-Game '--headless -- "" "a b" "c\"d" "tail\\"'
        try {
            Check ($p.WaitForExit(10000) -and $p.ExitCode -eq 23) 'child exit code lost'
            $received = [IO.File]::ReadAllLines($marker)
            $expected = @('--headless', '--', '', 'a b', 'c"d', 'tail\')
            Check (($received.Count -eq $expected.Count) -and ([string]::Join('|', $received) -ceq [string]::Join('|', $expected))) 'argument forwarding changed a token'
        } finally { $p.Dispose() }
        Check ((Get-Item -LiteralPath $launcher).VersionInfo.FileVersion -eq '1.2.3.4') 'launcher lost game version'
        $before = Join-Path $lab 'before.res'
        $after = Join-Path $lab 'after.res'
        [LedgerLauncherResources]::Export($engine, $before)
        [LedgerLauncherResources]::Export($launcher, $after)
        Check ((Get-FileHash -LiteralPath $before).Hash -eq (Get-FileHash -LiteralPath $after).Hash) 'game Win32 resources changed'
    }
    if ($Case -in @('all', 'arguments')) {
        foreach ($bad in @('--path fixture', '--main-pack fixture', '--scene fixture', '-s fixture',
                           '--script fixture', '--main-loop Fixture', '--scene=fixture', 'project.godot',
                           'res://fixture.tscn', 'fixture.gd', 'uid://fixture', '--language -- fixture')) {
            Expect-Rejection ('--headless ' + $bad)
        }
        foreach ($separator in @('--', '++')) {
            $argsText = "--headless --quit --rendering-method gl_compatibility --audio-driver Dummy --resolution 1280x720 --position -5,10 --windowed $separator --scene fixture.tscn"
            $p = Start-Game $argsText
            try {
                Check ($p.WaitForExit(10000) -and $p.ExitCode -eq 23) 'normal player options rejected'
                Check (([IO.File]::ReadAllLines($marker) -join ' ') -ceq $argsText) 'player or game arguments changed'
            } finally { $p.Dispose() }
        }
    }
    if ($Case -in @('all', 'tamper')) {
        foreach ($target in @($pack, $engine, $sidecar)) {
            $original = [IO.File]::ReadAllBytes($target)
            $changed = $original.Clone()
            $changed[-1] = $changed[-1] -bxor 1
            [IO.File]::WriteAllBytes($target, $changed)
            Expect-Rejection
            [IO.File]::WriteAllBytes($target, $original)
        }
        Move-Item -LiteralPath $sidecar -Destination (Join-Path $lab 'moved')
        Expect-Rejection
        Move-Item -LiteralPath (Join-Path $lab 'moved') -Destination $sidecar
        foreach ($extra in @((Join-Path $stage 'override.cfg'), (Join-Path $runtime 'override.cfg'), (Join-Path $runtime 'assets/extra.dll'))) {
            [IO.File]::WriteAllText($extra, 'fixture')
            Expect-Rejection
            Remove-Item -LiteralPath $extra
        }
        $extraDir = Join-Path $runtime 'unlisted'
        New-Item -ItemType Directory -Path $extraDir | Out-Null
        Expect-Rejection
        [IO.Directory]::Delete($extraDir)
    }
    if ($Case -in @('all', 'locked')) {
        if (Test-Path -LiteralPath $marker) { Remove-Item -LiteralPath $marker }
        $child = Start-Game '--headless -- --wait'
        $deadline = [DateTime]::UtcNow.AddSeconds(5)
        while (-not (Test-Path -LiteralPath $marker) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 50 }
        Check (Test-Path -LiteralPath $marker) 'fixture never started'
        foreach ($target in @($pack, $engine, $sidecar)) {
            $blocked = $false
            try { [IO.File]::Open($target, 'Open', 'Write', 'ReadWrite').Dispose() }
            catch [IO.IOException] { $blocked = $true }
            Check $blocked 'a checked file could be written during play'
        }
        [IO.File]::WriteAllText($marker + '.done', '')
        Check ($child.WaitForExit(5000) -and $child.ExitCode -eq 23) 'game did not return after lock check'
        [IO.File]::Open($pack, 'Open', 'Write', 'ReadWrite').Dispose()
    }
    Write-Output "PASS Windows integrity $Case ($checks checks)"
} finally {
    $env:LEDGER_TEST_MARKER = $envBefore
    if ($child) {
        [IO.File]::WriteAllText($marker + '.done', '')
        $null = $child.WaitForExit(12000)
        $child.Dispose()
    }
    if (Test-Path -LiteralPath $lab) {
        Assert-LedgerPlainPath $lab
        $resolved = (Resolve-Path -LiteralPath $lab).ProviderPath
        if ($resolved -ne $lab -or [IO.Path]::GetDirectoryName($resolved) -ne $base) { throw 'Unexpected integrity fixture path.' }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
