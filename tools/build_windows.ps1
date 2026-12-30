# 出 Windows 包。
#
# 两种产物：
#   release  —— 默认玩家包使用配套加密模板，根目录启动器校验 runtime 内引擎与 PCK。
#   portable —— 便携包（导出的 .pck + 仓库里那台编辑器二进制当运行时），不需要模板，
#               能双击就玩，但体积大（≈400 MB）且带着编辑器；用来给人试玩、验资源是否都进包。
#
# 用法：
#   powershell -File tools\build_windows.ps1              # 已配置模板则尝试 release，缺配套密钥时中止
#   powershell -File tools\build_windows.ps1 -Mode portable
#   powershell -File tools\build_windows.ps1 -Mode release  # 没模板会直接报错退出
#
# 玩家模板由 tools/build_encrypted_windows_template.ps1 从固定版本源码编译并登记。
# 控制台预设使用已校验的官方模板。两类模板均在项目忽略目录中。

param(
	[string]$OutDir = "build/windows",
	[string]$Preset = "Windows Desktop",
	[ValidateSet("auto", "release", "portable")]
	[string]$Mode = "auto",
	[string]$TemplatesDir = '',
	[string]$KeyFile = '',
	[switch]$BakeOpening
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'windows_templates.ps1')
$godot = Join-Path $root "tools\godot\Godot_v4.7.2-stable_win64_console.exe"
$runtime = Join-Path $root "tools\godot\Godot_v4.7.2-stable_win64.exe"

if (-not (Test-Path $godot)) {
	throw "找不到引擎：$godot（tools/godot/ 不入库，见 README）"
}

# 引擎版本 → 模板目录名（4.7.2.stable）
$versionLine = & $godot --version
if ($LASTEXITCODE -ne 0) { throw "读取引擎版本失败（退出码 $LASTEXITCODE）。" }
$version = ($versionLine -split '\.official')[0]     # 4.7.2.stable
if (-not $version) { throw "读不出引擎版本：$versionLine" }
$officialTemplates = Join-Path $root "tools/godot/export-templates/$version"
$playerPreset = $Preset -eq 'Windows Desktop'
if ($Preset -eq 'Windows Desktop (portable)') {
	if ($Mode -eq 'release') { throw 'The portable preset is for portable builds only.' }
	$Mode = 'portable'
}
$usingDefaultDirectory = -not $TemplatesDir
if ($usingDefaultDirectory) {
	$TemplatesDir = if ($playerPreset) { Join-Path $root "tools/godot/encrypted/templates/$version" } else { $officialTemplates }
}
$hasTemplates = Test-Path -LiteralPath $TemplatesDir -PathType Container

if ($Mode -eq "auto") {
	$Mode = if ($hasTemplates -or ($usingDefaultDirectory -and (Test-Path -LiteralPath $officialTemplates))) { "release" } else { "portable" }
}
$playerRelease = $Mode -eq 'release' -and $playerPreset
$generated = Join-Path $root '.godot/exported'
if ($BakeOpening) {
	if (-not $playerRelease -or -not (Test-Path -LiteralPath (Join-Path $root 'scenes/OpeningPalette.scn') -PathType Leaf)) {
		throw 'Use build_windows_clean.ps1 -Mode release -BakeOpening to generate the opening palette.'
	}
	Assert-LedgerPlainPath $generated
	if (Test-Path -LiteralPath $generated) {
		foreach ($folder in Get-ChildItem -LiteralPath $generated -Directory -Force) {
			Assert-LedgerPlainPath $folder.FullName
			if (Test-Path -LiteralPath (Join-Path $folder.FullName 'shader_baker')) { throw 'A fresh shader export directory is required.' }
		}
	}
}
if ($playerRelease) {
	$Preset = 'Windows Desktop'
	. (Join-Path $PSScriptRoot 'windows_build_key.ps1')
	. (Join-Path $PSScriptRoot 'windows_pck_encryption.ps1')
	if (-not $KeyFile) { $KeyFile = Join-Path $root 'tools/godot/encrypted/key.dpapi' }
	$KeyFile = [IO.Path]::GetFullPath($KeyFile)
	$key = Get-LedgerBuildKey -KeyFile $KeyFile
	$verifiedTemplate = Get-VerifiedWindowsTemplates $TemplatesDir $version (Get-LedgerKeyId -Key $key) ($KeyFile + '.template.dpapi')
} elseif ($Mode -eq 'release') {
	$verifiedTemplate = Get-VerifiedWindowsTemplates -TemplatesDir $TemplatesDir -Version $version
} elseif ($playerPreset) {
	$Preset = 'Windows Desktop (portable)'
}

if ([IO.Path]::IsPathRooted($OutDir)) { $out = [IO.Path]::GetFullPath($OutDir) }
else { $out = [IO.Path]::GetFullPath((Join-Path $root $OutDir)) }
$out = $out.TrimEnd([IO.Path]::DirectorySeparatorChar)
$parent = [IO.Path]::GetDirectoryName($out)
$leaf = [IO.Path]::GetFileName($out)
$rootPath = [IO.Path]::GetFullPath($root).TrimEnd([IO.Path]::DirectorySeparatorChar)
if (-not $parent -or -not $leaf -or $out -eq $rootPath -or $rootPath.StartsWith($out + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
	throw "输出目录不能是项目根、它的上级或磁盘根：$out"
}
if (Test-Path -LiteralPath $out) {
	$existing = Get-Item -LiteralPath $out -Force
	if (-not $existing.PSIsContainer -or ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
		throw "输出路径不是普通目录：$out"
	}
}
Assert-LedgerPlainPath $parent
New-Item -ItemType Directory -Force -Path $parent | Out-Null
$token = [Guid]::NewGuid().ToString('N')
$stage = Join-Path $parent (".$leaf.staging-$token")
$backup = Join-Path $parent ("$leaf.previous-$token")
$templateWork = Join-Path $parent (".$leaf.templates-$token")
if (Test-Path -LiteralPath $backup) { throw "备份路径已存在：$backup" }
New-Item -ItemType Directory -Path $stage -ErrorAction Stop | Out-Null
$exe = Join-Path $stage "劫余录.exe"
$pck = Join-Path $stage "劫余录.pck"
$oldMoved = $false
$published = $false
$oldAppData = $env:APPDATA
$oldLocalAppData = $env:LOCALAPPDATA
$templateWorkCreated = $false

# The console preset embeds the pack. Only accept a release without a separate
# pck when the selected preset explicitly says so; stale pcks can never satisfy it.
function Test-EmbeddedPreset([string]$name) {
	$configPath = Join-Path $root 'export_presets.cfg'
	if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) { return $false }
	$section = ''
	$index = ''
	$embed = @{}
	foreach ($line in Get-Content -LiteralPath $configPath -Encoding UTF8) {
		if ($line -match '^\[preset\.(\d+)(\.options)?\]$') {
			$section = $Matches[1] + $Matches[2]
		} elseif (-not $section.EndsWith('.options') -and $line -match '^name="(.*)"$' -and $Matches[1] -ceq $name) {
			$index = $section
		} elseif ($section.EndsWith('.options') -and $line -match '^binary_format/embed_pck=(true|false)$') {
			$embed[$section] = $Matches[1] -eq 'true'
		}
	}
	return ($index -ne '' -and $embed.ContainsKey($index + '.options') -and $embed[$index + '.options'])
}

function Assert-NoCustomReleaseTemplate([string]$name) {
	$configPath = Join-Path $root 'export_presets.cfg'
	$section = ''
	$index = ''
	$custom = @{}
	foreach ($line in Get-Content -LiteralPath $configPath -Encoding UTF8) {
		if ($line -match '^\[preset\.(\d+)(\.options)?\]$') { $section = $Matches[1] + $Matches[2] }
		elseif (-not $section.EndsWith('.options') -and $line -match '^name="(.*)"$' -and $Matches[1] -ceq $name) { $index = $section }
		elseif ($section.EndsWith('.options') -and $line -match '^custom_template/release="(.*)"$') { $custom[$section] = $Matches[1] }
	}
	if ($index -ne '' -and $custom.ContainsKey($index + '.options') -and $custom[$index + '.options'] -ne '') {
		throw 'Release preset cannot override the verified Windows template.'
	}
}

Write-Host "引擎：$version"
Write-Host "模式：$Mode"
Write-Host "输出：$out"

try {
	if ($Mode -eq "release") {
		Assert-NoCustomReleaseTemplate $Preset
		if (Test-Path -LiteralPath $templateWork) { throw "临时模板目录已存在：$templateWork" }
		New-Item -ItemType Directory -Path $templateWork | Out-Null
		$templateWorkCreated = $true
		$env:APPDATA = Join-Path $templateWork 'appdata'
		$env:LOCALAPPDATA = Join-Path $templateWork 'localappdata'
		New-Item -ItemType Directory -Path $env:APPDATA,$env:LOCALAPPDATA | Out-Null
		$isolatedTemplates = Join-Path $env:APPDATA "Godot\export_templates\$version"
		$isolatedTemplate = Copy-VerifiedWindowsTemplates $verifiedTemplate $isolatedTemplates $version
		if ($playerRelease) {
			$exportExit = Invoke-LedgerEncryptedExport -Editor $godot -ProjectRoot $root -Preset $Preset -OutputPath $exe -EncryptionKey $key -BakeOpening:$BakeOpening
		} else {
			& $godot --headless --path $root --export-release $Preset $exe
			$exportExit = $LASTEXITCODE
		}
	} else {
		& $godot --headless --path $root --export-pack $Preset $pck
		$exportExit = $LASTEXITCODE
	}
	if ($exportExit -ne 0) { throw "Godot 导出失败（退出码 $exportExit）；原输出未替换。" }
	$hasPck = (Test-Path -LiteralPath $pck -PathType Leaf) -and (Get-Item -LiteralPath $pck).Length -gt 0
	$embedded = $Mode -eq "release" -and (Test-EmbeddedPreset $Preset)
	if (-not $hasPck -and -not $embedded) {
		throw "导出没有生成非空资源包：$pck；原输出未替换。"
	}
	if ($Mode -eq "portable") {
		if (-not (Test-Path -LiteralPath $runtime -PathType Leaf)) { throw "找不到便携运行时：$runtime" }
		Copy-Item -LiteralPath $runtime -Destination $exe
	}
	if (-not (Test-Path -LiteralPath $exe -PathType Leaf) -or (Get-Item -LiteralPath $exe).Length -eq 0) {
		throw "导出没有生成非空程序：$exe；原输出未替换。"
	}
	if ($playerRelease) {
		$auditOptions = @{}
		if ($BakeOpening) {
			$caches = @(foreach ($folder in Get-ChildItem -LiteralPath $generated -Directory -Force) {
				Assert-LedgerPlainPath $folder.FullName
				$cache = Join-Path $folder.FullName 'shader_baker/Windows/vulkan'
				if ($folder.Name -cmatch '^[0-9]+$' -and (Test-Path -LiteralPath $cache -PathType Container)) { $cache }
			})
			if ($caches.Count -ne 1) { throw 'Expected exactly one fresh Godot Vulkan shader export.' }
			$auditOptions.OpeningCache = $caches[0]
			$streets = Join-Path $root 'scenes/streets'
			Assert-LedgerPlainPath $streets
			$auditOptions.Streets = @(Get-ChildItem -LiteralPath $streets -File | ForEach-Object { $_.Name })
		}
		& (Join-Path $PSScriptRoot 'assert_release_pack.ps1') -PackPath $pck -EncryptionKey $key @auditOptions
		. (Join-Path $PSScriptRoot 'windows_integrity.ps1')
		Install-LedgerIntegrityLauncher -Stage $stage -GameName '劫余录'
	}
	$modeText = if ($Mode -eq "portable") {
		"这是便携试玩包，使用开发引擎作为运行时，体积较大。"
	} else {
		"这是通过 Godot 导出模板生成的 Windows 试玩包。"
	}
	$packText = if ($embedded) { "资源已嵌入 exe。" } else { "请保持 exe 和同名 pck 在同一文件夹。" }
	if ($playerRelease) {
		$packText = "请保留完整的 runtime 文件夹。启动时会离线校验引擎和资源。如果提示校验失败，请从原下载渠道重新解压完整包。"
		if ($BakeOpening) {
			$packText += "`r`n点「新开一卷」后，渡船画面表示正在进城。看到临川桥和两岸铺面就能走动，无需等远处街巷载入。"
		} else {
			$packText += "`r`n首次进城或更新显卡驱动后，渡船画面可能停留较久。等街巷出现即可操作，无需再点一次。"
		}
	}
	# 档案落点跟 Game.res_is_readonly 走：便携包的运行时不是导出模板，res:// 是本文件夹，能写就写在这里
	$memoryText = if ($Mode -eq "portable") {
		"前世档案 Memory.md 写在本文件夹里；本文件夹不可写时改写到上面那个目录。"
	} else {
		"前世档案 Memory.md 也在上面那个目录。"
	}
	$readme = @"
劫余录 The Survivor's Ledger —— Windows 试玩包

双击「劫余录.exe」即可开始。$packText
$modeText

【本包离线】
本包只用内置世情。局内状态和前世档案都留在本机，也不会产生服务费用。
局内「设置」里会显示「动态世情：本包离线」。

【第一次玩】
转动视角时若有卡顿，打开「设置 → 画面」，选择「流畅」。文字大小和清晰度不变。
点「新开一卷」就进城。先去米行装米，去杂货铺装柴，回家卸货。
进院后先看井边的桂娘，打水、生火、煮粥，天黑前查查南窗。遇到守夜先点「推演」试试。
先把第一夜过好。手里只剩一捆柴时，翻「随身手记」看看粥和夜火怎么安排。
「玩法说明」里有十个可动手的练习。试试守窗、牵人、给巷口拼门牌，重来不耗原卷物资。
想走完整个故事就守到第一百夜。共五幕，可以随时分段玩，回到标题点「续写此录」。
续写回院会先暂停。点左下角的播放键继续走时。
第 5 日起，点「一览」摊开今日笺，挑一件事记在院里。两件事赶在一起，能缓的可选「明早提醒」。

【只想试一段】
标题的「玩法说明」和「存档备份」里都能进「百日试读」，也能选本机的 .jyz。
如果带有「试玩卷」文件夹，可以从 52 个时刻里挑。「动手试试」有 14 段，
可以试第 3 日留柴、第 9 日分水、第 13 日跟阿黄寻物、第 27 日补门牌，或第 33 夜护车。
在第 80 夜的战报里试试「重排这一轮」，看看换个守位能不能保住窗。
「首卷岔路」可以试留料、封阵和乘船。卷尾三页含剧透。
这些存档来自书生自动走完的三条路线。同一天的两页，可能是两种不同的选择。
点「试读」可以重来或结束，原卷不变。要替换当前一局才选「导入一局」。

【怎么把结果发回来】
在生死簿残页、结局页或标题点「导出试玩报告」，游玩中也可从「设置」进入。
只想看玩了多久，在百日剧情里点「本卷用时」。想留一份就点「只导出用时单」，
文件 play-time.json 里没有存档和反馈答案。亲自首次通关后，可在合卷前确认首通。
若要反馈卡点，可选填三问，点「导出完整报告」或「导出到本机」。完整报告可能附带存档。
导出都只写入本机。成功后会显示路径，分享前请先查看内容。画面问题可另附截图。
残页上点「合上此录」会删掉这一局的存档，请先导出再合上。

存档与设置位置：%APPDATA%\Godot\app_userdata\劫余录\
存档 save.json（另有上一版的 save.json.bak）、跨轮回底稿 meta.json，设置 input.cfg / video.cfg。
$memoryText

【内置字体】
中文字体随包携带，无需安装系统楷体。字体来源和完整 OFL 许可见同目录「字体许可.txt」。

【游戏引擎】
本游戏使用 Godot Engine。引擎及所含开源组件的许可：https://godotengine.org/license
"@
	Set-Content -LiteralPath (Join-Path $stage "读我.txt") -Value $readme -Encoding UTF8
	$fontLicenses = Join-Path $root 'assets/fonts/LICENSES.txt'
	if (-not (Test-Path -LiteralPath $fontLicenses -PathType Leaf) -or (Get-Item -LiteralPath $fontLicenses).Length -eq 0) {
		throw '缺少字体许可；原输出未替换。'
	}
	Copy-Item -LiteralPath $fontLicenses -Destination (Join-Path $stage '字体许可.txt')
	$engineFiles = @(
		Get-LedgerFileRecord $godot ([IO.Path]::GetFileName($godot))
		Get-LedgerFileRecord $runtime ([IO.Path]::GetFileName($runtime))
	)
	$provenance = [ordered]@{
		schema_version = 1
		mode = $Mode
		engine = [ordered]@{ version = $version; files = $engineFiles }
		template = $(if ($Mode -eq 'release') { $isolatedTemplate.Manifest } else { $null })
		files = @(Get-LedgerPackageFiles $stage)
	}
	$provenance | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $stage 'package-provenance.json') -Encoding UTF8

	# Keep the previous directory intact; a new package never mixes old files or modes.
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
	$exe = Join-Path $out "劫余录.exe"
	$pck = if ($playerRelease) { Join-Path $out 'runtime/劫余录.pck' } else { Join-Path $out '劫余录.pck' }
	Write-Host "做好：$exe（$([math]::Round((Get-Item -LiteralPath $exe).Length / 1MB, 1)) MB）"
	if ($hasPck) { Write-Host "       $pck（$([math]::Round((Get-Item -LiteralPath $pck).Length / 1MB, 1)) MB）" }
	if ($oldMoved) { Write-Host "原输出完整保留在：$backup" }
	Write-Host "下一步：双击 exe 试玩；存档在 %APPDATA%\Godot\app_userdata\劫余录\"
} finally {
	if ($playerRelease) { [Array]::Clear($key, 0, $key.Length) }
	$env:APPDATA = $oldAppData
	$env:LOCALAPPDATA = $oldLocalAppData
	if ($templateWorkCreated -and (Test-Path -LiteralPath $templateWork -PathType Container)) {
		Assert-LedgerPlainPath $templateWork
		$resolvedTemplates = (Resolve-Path -LiteralPath $templateWork).ProviderPath
		if ($resolvedTemplates -eq [IO.Path]::GetFullPath($templateWork) -and [IO.Path]::GetDirectoryName($resolvedTemplates) -eq $parent) {
			Remove-Item -LiteralPath $templateWork -Recurse -Force
		} else { Write-Warning "临时模板目录路径发生变化，未清理：$templateWork" }
	}
	# This GUID-named directory was created by this invocation, never supplied by a user.
	if (-not $published -and (Test-Path -LiteralPath $stage -PathType Container)) {
		$resolvedStage = (Resolve-Path -LiteralPath $stage).ProviderPath
		$stageItem = Get-Item -LiteralPath $stage -Force
		if ($resolvedStage -eq [IO.Path]::GetFullPath($stage) -and -not ($stageItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
			Remove-Item -LiteralPath $stage -Recurse -Force
		} else {
			Write-Warning "临时目录路径发生变化，未清理：$stage"
		}
	}
}
