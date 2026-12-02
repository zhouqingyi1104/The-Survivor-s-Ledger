# Build a playtest package from one committed tree, never the worktree.
param(
    [string]$Commit = 'HEAD',
    [string]$OutDir = 'build/windows-clean',
    [ValidateSet('portable', 'release')]
    [string]$Mode = 'portable',
    [string]$TemplatesDir = '',
    [string]$KeyFile = ''
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot)).TrimEnd('\')
. (Join-Path $PSScriptRoot 'windows_templates.ps1')
$engine = Join-Path $root 'tools/godot/Godot_v4.7.2-stable_win64.exe'
$console = Join-Path $root 'tools/godot/Godot_v4.7.2-stable_win64_console.exe'
foreach ($binary in @($engine, $console)) {
    if (-not (Test-Path -LiteralPath $binary -PathType Leaf)) { throw "找不到本地 Godot 引擎：$binary" }
}
# Capture the template before APPDATA changes. An explicit release never falls back.
$versionLine = & $console --version
if ($LASTEXITCODE -ne 0) { throw "读取引擎版本失败（退出码 $LASTEXITCODE）。" }
$version = ($versionLine -split '\.official')[0]
if (-not $version) { throw "读不出引擎版本：$versionLine" }
$sha = (& git -C $root rev-parse --verify --end-of-options "$Commit^{commit}" 2>&1)
if ($LASTEXITCODE -ne 0 -or $sha -notmatch '^[0-9a-f]{40}$') { throw "无法解析提交：$Commit" }
$tree = & git -C $root ls-tree -r --full-tree $sha
if ($LASTEXITCODE -ne 0) { throw '读取提交树失败。' }
if (@($tree | Where-Object { $_ -match '^160000 ' }).Count -gt 0) { throw '提交包含子模块，干净构建尚不支持。' }
if (@($tree | Where-Object { $_ -match '^120000 ' }).Count -gt 0) { throw '提交包含符号链接，干净构建尚不支持。' }
$paths = & git -C $root ls-tree -r --name-only $sha
if ($LASTEXITCODE -ne 0) { throw '读取提交路径失败。' }
$encrypted = $Mode -eq 'release' -and $paths -ccontains 'tools/windows_pck_encryption.ps1'
if ($encrypted) {
    . (Join-Path $PSScriptRoot 'windows_build_key.ps1')
    if (-not $TemplatesDir) { $TemplatesDir = Join-Path $root "tools/godot/encrypted/templates/$version" }
    if (-not $KeyFile) { $KeyFile = Join-Path $root 'tools/godot/encrypted/key.dpapi' }
    $KeyFile = [IO.Path]::GetFullPath($KeyFile)
    $key = Get-LedgerBuildKey -KeyFile $KeyFile
    try { $verifiedTemplate = Get-VerifiedWindowsTemplates $TemplatesDir $version (Get-LedgerKeyId -Key $key) ($KeyFile + '.template.dpapi') }
    finally { [Array]::Clear($key, 0, $key.Length) }
} elseif ($Mode -eq 'release') {
    if (-not $TemplatesDir) { $TemplatesDir = Join-Path $root "tools/godot/export-templates/$version" }
    $verifiedTemplate = Get-VerifiedWindowsTemplates -TemplatesDir $TemplatesDir -Version $version
}
foreach ($attrPath in @($paths | Where-Object { $_ -match '(^|/)\.gitattributes$' })) {
    $attrs = & git -C $root show "${sha}:$attrPath"
    if ($LASTEXITCODE -ne 0) { throw "读取属性文件失败：$attrPath" }
    if (@($attrs | Where-Object { $_ -match 'filter=lfs' -and $_ -notmatch '^\s*#' }).Count -gt 0) { throw '提交使用 Git LFS，干净构建尚不支持。' }
}
$pointers = & git -C $root grep -l -I -E '^version https://git-lfs\.github\.com/spec/v1$' $sha --
if ($LASTEXITCODE -eq 0 -and $pointers) { throw '提交包含 Git LFS 指针，干净构建尚不支持。' }
if ($LASTEXITCODE -gt 1) { throw 'Git LFS 指针检查失败。' }

if ([IO.Path]::IsPathRooted($OutDir)) { $out = [IO.Path]::GetFullPath($OutDir) }
else { $out = [IO.Path]::GetFullPath((Join-Path $root $OutDir)) }
$out = $out.TrimEnd('\')
$parent = [IO.Path]::GetDirectoryName($out)
$leaf = [IO.Path]::GetFileName($out)
if (-not $parent -or -not $leaf -or $out -eq $root -or $root.StartsWith($out + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw "输出目录不能是项目根、它的上级或磁盘根：$out"
}
if ($out.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase) -and -not $out.StartsWith((Join-Path $root 'build') + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw "项目内的输出目录必须位于 build/ 下：$out"
}
if (Test-Path -LiteralPath $out) {
    $existing = Get-Item -LiteralPath $out -Force
    if (-not $existing.PSIsContainer -or ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "输出路径不是普通目录：$out" }
}
Assert-LedgerPlainPath $parent
New-Item -ItemType Directory -Force -Path $parent | Out-Null
$token = [guid]::NewGuid().ToString('N')
$work = Join-Path ([IO.Path]::GetTempPath()) "ledger-clean-$token"
if ([IO.Path]::GetFullPath($work).StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)) { throw '临时目录位于项目内，请将 TEMP 指向项目外。' }
$stage = Join-Path $parent ".$leaf.staging-$token"
$backup = Join-Path $parent "$leaf.previous-$token"
if ((Test-Path -LiteralPath $work) -or (Test-Path -LiteralPath $stage) -or (Test-Path -LiteralPath $backup)) { throw '临时路径已存在。' }
New-Item -ItemType Directory -Path $work,$stage | Out-Null
$oldAppData = $env:APPDATA
$oldLocalAppData = $env:LOCALAPPDATA
$oldMoved = $false
$published = $false
try {
    $source = Join-Path $work 'source'
    $archive = Join-Path $work 'source.zip'
    $env:APPDATA = Join-Path $work 'appdata'
    $env:LOCALAPPDATA = Join-Path $work 'localappdata'
    New-Item -ItemType Directory -Path $source,$env:APPDATA,$env:LOCALAPPDATA | Out-Null
    if ($Mode -eq 'release') {
        $isolatedTemplates = Join-Path $env:APPDATA "Godot/export_templates/$version"
        $isolatedTemplate = Copy-VerifiedWindowsTemplates $verifiedTemplate $isolatedTemplates $version
    }
    & git -C $root archive --format=zip "--output=$archive" $sha
    if ($LASTEXITCODE -ne 0) { throw '提取提交失败。' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($archive, $source)
    # Bake the archived revision into the PCK, so reports follow the running game
    # even when the adjacent build manifest is missing or belongs to another copy.
    $buildSetting = @('', '[playtest_build]', ('source_commit="' + $sha + '"'), '') -join [Environment]::NewLine
    [IO.File]::AppendAllText((Join-Path $source 'project.godot'), $buildSetting, [Text.UTF8Encoding]::new($false))
    $sourceTools = Join-Path $source 'tools/godot'
    New-Item -ItemType Directory -Force -Path $sourceTools | Out-Null
    Copy-Item -LiteralPath $engine,$console -Destination $sourceTools
    $sourceConsole = Join-Path $sourceTools ([IO.Path]::GetFileName($console))
    $builder = Join-Path $source 'tools/build_windows.ps1'
    if (-not (Test-Path -LiteralPath $builder -PathType Leaf)) { throw '该提交没有 Windows 打包脚本。' }
    if ($Mode -eq 'release' -and -not (Test-Path -LiteralPath (Join-Path $source 'tools/windows_templates.ps1') -PathType Leaf)) {
        throw '该提交尚不支持经过模板校验的 release 构建。'
    }
    Write-Host "构建提交：$sha（不包含工作区未提交或未跟踪内容）"
    Write-Host '正在隔离环境中导入资源……'
    $importLog = Join-Path $work 'import.log'
    & $sourceConsole --headless --editor --path $source --import --quit *> $importLog
    $importExit = $LASTEXITCODE
    $importErrors = @(Select-String -LiteralPath $importLog -Pattern 'SCRIPT ERROR|^ERROR:' -CaseSensitive:$false)
    if ($importExit -ne 0 -or $importErrors.Count -gt 0) {
        $importErrors | ForEach-Object { Write-Host $_.Line }
        throw "资源导入失败（退出码 $importExit，错误数 $($importErrors.Count)）。"
    }
    $builderArgs = @('-NoProfile', '-File', $builder, '-Mode', $Mode)
    if ($Mode -eq 'release') { $builderArgs += @('-TemplatesDir', $isolatedTemplate.Directory) }
    if ($encrypted) { $builderArgs += @('-KeyFile', $KeyFile) }
    & powershell.exe @builderArgs
    if ($LASTEXITCODE -ne 0) { throw "$Mode 包构建失败（退出码 $LASTEXITCODE）。" }
    $package = Join-Path $source 'build/windows'
    # Historical revisions use their own builder and store the pack next to the engine.
    $guarded = $Mode -eq 'release' -and (Test-Path -LiteralPath (Join-Path $source 'tools/windows_integrity.ps1') -PathType Leaf)
    $requiredFiles = @('劫余录.exe', '读我.txt', '字体许可.txt')
    if ($guarded) { $requiredFiles += @('runtime/劫余录.exe', 'runtime/劫余录.pck') }
    else { $requiredFiles += '劫余录.pck' }
    foreach ($name in $requiredFiles) {
        $item = Join-Path $package $name
        if (-not (Test-Path -LiteralPath $item -PathType Leaf) -or (Get-Item -LiteralPath $item).Length -eq 0) { throw "包文件缺失或为空：$name" }
    }
    # Keep every actual exporter sidecar (including DLLs), with no stale files from older packages.
    foreach ($record in @(Get-LedgerPackageFiles $package)) {
        $sourceFile = Join-Path $package $record.path
        $destinationFile = Join-Path $stage $record.path
        New-Item -ItemType Directory -Force -Path ([IO.Path]::GetDirectoryName($destinationFile)) | Out-Null
        Copy-Item -LiteralPath $sourceFile -Destination $destinationFile
        $copied = Get-LedgerFileRecord $destinationFile $record.path
        if ($copied.sha256 -cne $record.sha256 -or $copied.size_bytes -ne $record.size_bytes) { throw "包文件复制后校验失败：$($record.path)" }
    }
    $runtimeText = if ($encrypted) {
        "运行时使用本机从 Godot $version 对应源码编译、与加密 PCK 配套的 Windows x64 模板。源码提交与模板构建信息见 package-provenance.json。"
    } elseif ($Mode -eq 'release') {
        "运行时使用通过固定官方 TPZ 来源、版本与逐文件 SHA256 校验的 Godot $version Windows x64 release 模板；不属于该源码提交。"
    } else {
        '便携运行时使用构建者本机 Godot 引擎，不属于该提交。'
    }
    @"
试玩包来源提交：$sha
游戏项目内容仅来自该提交，不包含构建者工作区未提交、未跟踪或忽略的文件。
也不含 .gitignore 排除的素材（如 cs-studio 铺面模型）：城里这些铺面会退回代码拼的厅堂，和开发机上看到的不同。
$runtimeText
构建模式：$Mode；引擎/模板与实际包目录逐文件大小、SHA256 见 package-provenance.json。
这是试玩包，不代表正式发行或玩家验收。
"@ | Set-Content -LiteralPath (Join-Path $stage '构建来源.txt') -Encoding UTF8
    $provenance = [ordered]@{
        schema_version = 1
        source_commit = $sha
        mode = $Mode
        engine = [ordered]@{
            version = $version
            files = @(
                Get-LedgerFileRecord $engine ([IO.Path]::GetFileName($engine))
                Get-LedgerFileRecord $console ([IO.Path]::GetFileName($console))
            )
        }
        template = $(if ($Mode -eq 'release') { $isolatedTemplate.Manifest } else { $null })
        files = @(Get-LedgerPackageFiles $stage)
    }
    $provenance | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $stage 'package-provenance.json') -Encoding UTF8
    if (Test-Path -LiteralPath $out) {
        Move-Item -LiteralPath $out -Destination $backup -ErrorAction Stop
        $oldMoved = $true
    }
    try {
        Move-Item -LiteralPath $stage -Destination $out -ErrorAction Stop
        $published = $true
    } catch {
        if ($oldMoved -and -not (Test-Path -LiteralPath $out)) {
            Move-Item -LiteralPath $backup -Destination $out -ErrorAction Stop
            $oldMoved = $false
        }
        throw
    }
    Write-Host "试玩包：$out"
    if ($oldMoved) { Write-Host "原输出保留在：$backup" }
} finally {
    $env:APPDATA = $oldAppData
    $env:LOCALAPPDATA = $oldLocalAppData
    foreach ($owned in @($work, $(if (-not $published) { $stage }))) {
        if ($owned -and (Test-Path -LiteralPath $owned -PathType Container)) {
            $item = Get-Item -LiteralPath $owned -Force
            $resolved = (Resolve-Path -LiteralPath $owned).ProviderPath
            if ($resolved -eq [IO.Path]::GetFullPath($owned) -and -not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                Remove-Item -LiteralPath $owned -Recurse -Force
            } else { Write-Warning "临时目录路径发生变化，未清理：$owned" }
        }
    }
}
