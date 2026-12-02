# Exercise the newly linked executable with a small encrypted pack before enrolling its digest.
function Test-LedgerEncryptedTemplate([string]$Executable, [byte[]]$Key) {
    $editor = Join-Path $PSScriptRoot 'godot/Godot_v4.7.2-stable_win64_console.exe'
    $root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../build/template-key-qa'))
    Assert-LedgerPlainPath $root
    $probe = Join-Path $root ([guid]::NewGuid().ToString('N'))
    $project = Join-Path $probe 'project'
    $runtime = Join-Path $probe 'runtime'
    $null = [IO.Directory]::CreateDirectory($project)
    $null = [IO.Directory]::CreateDirectory($runtime)
    $text = [Text.UTF8Encoding]::new($false)
    [IO.File]::WriteAllText((Join-Path $project 'project.godot'), @'
config_version=5
[application]
config/name="Ledger Template QA"
run/main_scene="res://main.tscn"
[rendering]
renderer/rendering_method="gl_compatibility"
'@, $text)
    [IO.File]::WriteAllText((Join-Path $project 'main.gd'), @'
extends Node
func _ready() -> void:
    print("[template-key-probe] OK")
    get_tree().quit()
'@, $text)
    [IO.File]::WriteAllText((Join-Path $project 'main.tscn'), @'
[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://main.gd" id="1"]
[node name="Probe" type="Node"]
script = ExtResource("1")
'@, $text)
    [IO.File]::WriteAllText((Join-Path $project 'export_presets.cfg'), @'
[preset.0]
name="Template QA"
platform="Windows Desktop"
export_filter="all_resources"
include_filter=""
exclude_filter=""
encrypt_pck=true
encrypt_directory=true
encryption_include_filters="*"
script_export_mode=2
[preset.0.options]
binary_format/architecture="x86_64"
'@, $text)
    $pack = Join-Path $runtime 'probe.pck'
    $exe = Join-Path $runtime 'probe.exe'
    $stdout = Join-Path $probe 'stdout.log'
    $stderr = Join-Path $probe 'stderr.log'
    $oldKey = $env:GODOT_SCRIPT_ENCRYPTION_KEY
    $oldAppData = $env:APPDATA
    $oldLocalAppData = $env:LOCALAPPDATA
    try {
        $env:APPDATA = Join-Path $probe 'appdata'
        $env:LOCALAPPDATA = Join-Path $probe 'localappdata'
        $null = [IO.Directory]::CreateDirectory($env:APPDATA)
        $null = [IO.Directory]::CreateDirectory($env:LOCALAPPDATA)
        & $editor --headless --path $project --import
        if ($LASTEXITCODE -ne 0) { throw 'Encrypted template smoke project import failed.' }
        try {
            $env:GODOT_SCRIPT_ENCRYPTION_KEY = [BitConverter]::ToString($Key).Replace('-', '')
            & $editor --headless --path $project --export-pack 'Template QA' $pack
            if ($LASTEXITCODE -ne 0) { throw 'Encrypted template smoke pack export failed.' }
        } finally { $env:GODOT_SCRIPT_ENCRYPTION_KEY = $null }
        $header = [IO.BinaryReader]::new([IO.File]::OpenRead($pack))
        try {
            if ($header.ReadUInt32() -ne 0x43504447 -or $header.ReadUInt32() -ne 4) { throw 'Unexpected smoke pack format.' }
            $header.BaseStream.Position = 20
            if ($header.ReadUInt32() -ne 3) { throw 'Smoke pack did not contain an encrypted directory.' }
        } finally { $header.Dispose() }
        Copy-Item -LiteralPath $Executable -Destination $exe
        $process = Start-Process -FilePath $exe -ArgumentList '--headless','--quit-after','120' -WorkingDirectory $runtime -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr -PassThru
        try {
            $null = $process.Handle
            $deadline = [DateTime]::UtcNow.AddSeconds(30)
            while (-not $process.WaitForExit(250)) {
                # Windows can display a native project-load error before the headless renderer starts.
                if (Select-String -LiteralPath $stderr -SimpleMatch "Can't open encrypted pack directory." -Quiet) {
                    $process.Kill()
                    $process.WaitForExit()
                    throw "Template could not decrypt the smoke project. Diagnostics: $probe"
                }
                if ([DateTime]::UtcNow -ge $deadline) {
                    $process.Kill()
                    $process.WaitForExit()
                    throw "Encrypted template smoke probe timed out. Diagnostics: $probe"
                }
            }
            if ($process.ExitCode -ne 0 -or @(Select-String -LiteralPath $stdout -SimpleMatch '[template-key-probe] OK').Count -ne 1) {
                throw "Template did not run the encrypted project. Diagnostics: $probe"
            }
        } finally { $process.Dispose() }
    } finally {
        $env:APPDATA = $oldAppData
        $env:LOCALAPPDATA = $oldLocalAppData
        $env:GODOT_SCRIPT_ENCRYPTION_KEY = $oldKey
        if ([IO.File]::Exists($exe)) { [IO.File]::Delete($exe) }
    }
    Write-Host "Encrypted template runtime smoke PASS. Evidence: $probe"
}
