# 独立 Windows 程序（2026-11-05）

## 玩家包的源码检查

当前提交的 Windows 玩家 release 使用 Godot 原生 AES-256 加密 PCK 目录和全部条目。构建仅从 `assets/`、`data/`、`scenes/`、`scripts/` 收集游戏资源。替换旧包前，构建器用本机密钥逐条解密校验，并检查实际的项目入口、脚本重映射和压缩脚本标记。目录或单个条目以明文存储、夹带源码、密钥与模板不配对均会中止打包。

### 首次准备加密模板

Windows x64 构建机需要 Git、Python、Visual Studio 2022 C++ x64 工具链、Windows SDK 和项目使用的 Godot 4.7.2 编辑器。首次在项目根目录准备专用源码和 SCons 环境，后续可复用现有模板。

```powershell
New-Item -ItemType Directory -Force tools/godot/encrypted | Out-Null
New-Item -ItemType File -Force tools/godot/.gdignore | Out-Null
git clone --depth 1 --single-branch --branch 4.7.2-stable https://github.com/godotengine/godot.git tools/godot/encrypted/source
python -m venv tools/godot/encrypted-venv
./tools/godot/encrypted-venv/Scripts/python.exe -m pip install scons==4.9.1
powershell.exe -NoProfile -File tools/build_encrypted_windows_template.ps1 -Jobs 8
powershell.exe -NoProfile -File tools/build_windows_clean.ps1 -Commit HEAD -Mode release -OutDir build/protected-windows/player
```

模板脚本核对源码提交 `ed1daf0bf001b61586d9930840f2f1394092c079`，保留 Vulkan 和 OpenGL，关闭 D3D12。本机首次构建生成随机密钥，使用 Windows DPAPI 绑定当前用户，另存独立模板校验记录。普通打包只读取这两项。将完整玩家包复制到别的电脑即可游玩；开发密钥文件、构建缓存和模板校验记录留在构建机。迁移构建机时可在新机生成另一套模板和密钥，再用它们重建完整玩家包。

离线游戏的引擎包含解密所需信息，PCK 加密提高直接提取发行资源的成本。公开源码仓库仍可独立访问。[Godot PCK 加密说明](https://docs.godotengine.org/en/stable/engine_details/development/compiling/compiling_with_script_encryption_key.html)

## 受保护的 Windows 启动入口

双击包根目录的 `劫余录.exe`。它使用 Windows 自带的 .NET Framework 4.x，离线比对 `runtime/` 中每个运行文件的 SHA256。预期指纹编译进启动器。遇到文件修改、缺失或额外覆盖配置时，启动器会给出恢复提示并退出。玩家存档仍在原用户目录，校验不读取存档。完整性保护适用于从根目录启动器进入游戏；当前发行链尚未接入发行者签名或 Steam 购买授权。

使用 `tools/test_windows_release.ps1 -PackageDir <干净包目录> -Only integrity` 可在隔离副本上验证玩家入口、正常标题渲染、资源改动与额外配置的拒绝行为。`-Only headless` 和 `-Only visual` 直接测试 QA 副本中的引擎。开发用 portable 和控制台预设沿用原布局。下文记录此前版本的目录与实测结果。

状态：首版已实现，候选包定向验收完成。承接优化路线图 C2；2026-11-05 用户已明确批准下载并启用官方同版本模板。最终提交包的来源与验收结果另随包记录，不将候选对象或本地结果当作 CI/正式发行/玩家验收。

## 玩家得到什么

试玩包使用同版本 Godot 的 Windows x64 release 模板，提供独立 exe 与同名 PCK，沿用现有文件夹分发方式。程序带项目自己的图标，保留中文字体和完整许可、离线说明及干净来源；记录相对上一版便携包的实际体积变化。导出格式的 release 不等于已正式发行或玩家验收。

## 范围与验收合同

1. 新增构建依赖前遵循用户全局 AGENTS 规则「依赖变更先问」：官方 Godot 4.7.2 标准导出模板 TPZ，1,281,349,702 B，固定官方 URL、SHA512 与发布页摘要，放本项目忽略目录。只启用 Windows x64 release 模板及其必要数据；不升级现有引擎、不安装软件包、不动真实 `.env`。
2. `build_windows_clean.ps1` 增加显式 release 模式，仍从明确提交 `git archive` 提取，隔离用户目录。调用前捕获并验证模板与版本，复制到隔离构建环境使用，不能因 APPDATA 隔离丢失模板而静默降回 portable。保留现有 portable 路径，正式产物不含工作区改动或忽略素材。
3. 图标延续既有朱砂印章、旧纸与楷书方向，用项目自己的矢量资源接入工程和 Windows 导出设置。使用 Godot 4.7.2 内置 PE 资源修改，不新增 rcedit；不更改代码签名、证书、PCK 嵌入策略或游戏布局。
4. 仅做有证据的体积治理：排除测试、工具、文档与构建产物，保留实际运行需要的字体/贴图/音频/数据；不能为变小而缺字、漏图或丢声音。实际 exe/PCK 分别记字节与哈希，和 078fa1f 便携包对比。
5. 先补当前构建脚本测试的许可夹具，定向验证模板缺失/错版/校验失败、旧包保留、release 与 portable 正确分路及合法模板复制。失败只重跑对应项；不为过测试放宽现有来源或许可检查。
6. 从验证后的干净提交出包，使用真实导出 exe 核对 template/release/offline 特性、中文与实际 400/700 字重、57 件存货贴图、完整许可、数据表和资源；实际窗口检查标题、HUD/时钟、存货并验证存档往返。开发引擎运行的截图不能替代导出模板验证。
7. 新系统、数值调整、资产重绘、全量性能测试不在本批。保留文案及美术任务的未提交内容；按功能提交后立即正常推送并核对远端 SHA，读取 CI。下载/安装确认前继续文档、图标、脚本和夹具等独立工作，不执行依赖使用步骤。

## 未验收边界

无签名程序、独立机器的 SmartScreen/杀软表现、安装器、系统兼容矩阵、正式公开分发、真人整局与其它路线图的玩家验收均单列 NOT RUN。A4/A5、B4/B5、C3 无楷体实体环境不因本批打包自动变成通过。

模板来源：[官方 4.7.2 发布](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable)；图标/导出依据：[Godot Windows 导出](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_windows.html)。下节记录当次下载与文件校验结果。

## 已执行的依赖准备

`powershell.exe -NoProfile -File tools/install_windows_templates.ps1`：PASS。官方 TPZ 实际 1,281,349,702 B，SHA256 `f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011`，SHA512 `ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079`，均匹配官方发布记录。仅提取 `version.txt`、`windows_release_x86_64.exe`（109,268,480 B）、`icudt_godot.dat` 到忽略目录 `tools/godot/export-templates/4.7.2.stable/`；未安装到用户全局模板目录。该发行包没有 accesskit DLL，不凭源码中可选复制逻辑虚构实际依赖。

从项目根目录构建时，先锁定要交付的提交。示例取当前已提交的 HEAD，输出到后续探针使用的 `build/windows-release`。只在首次准备模板并取得下载授权后执行第一行；已有模板可直接执行后两行。

```powershell
powershell.exe -NoProfile -File tools/install_windows_templates.ps1 -Download
$sourceCommit = git rev-parse HEAD
powershell.exe -NoProfile -File tools/build_windows_clean.ps1 -Commit $sourceCommit -Mode release -OutDir build/windows-release
```

安装器校验完整下载的大小、两个官方摘要，再固定提取文件并生成逐文件 SHA256 来源记录。构建器拒绝缺失、错版、损坏或非 x64 模板，不自动下载，不在显式 release 失败时降为 portable。

## 定向验收记录

候选验证对象 `8c3ba386f38bbde38ee932a39b35728898caf228` 来自独立临时 Git index/commit-tree，未改变当前分支，未纳入文案任务的改动、未跟踪资源或忽略素材。正常提交前检视最终差异，提交后重新从最终 SHA 构建。后补的引擎许可链接另以对应 portable 用例定向验证。

| 验证 | 实际结果 |
|---|---|
| `powershell.exe -NoProfile -File tests/windows_build.ps1` | PASS，86 checks / 5 cases / 0 failures |
| `powershell.exe -NoProfile -File tests/windows_build_clean.ps1` | PASS，40 checks / 3 cases / 0 failures |
| 后补 Godot 许可链接：`tests/windows_build.ps1 -Case portable` | PASS，19 checks / 1 case / 0 failures；仅重跑对应项 |
| 安装器拒绝错误 TPZ，比较原模板来源哈希 | PASS，拒绝且已验证的模板未改 |
| `build_windows_clean.ps1 -Commit <候选SHA> -Mode release -OutDir build/windows-release-candidate` | PASS，实际导出 exit 0；独立 exe + PCK，保留 2 份完整字体 OFL |
| 实际 Windows PE 资源及目录来源 | PASS，16/32/48/64/128/256 六档实际图标；文件/产品版本 `0.10.0.0`；目录 5 份文件逐一复核大小/哈希，另有来源 JSON |
| 同字节 exe/PCK QA 副本：headless | PASS_WITH_WARNINGS，323 checks，exit 0，完整完成标记；20 表、57 贴图/55 Atlas、无系统回退的中文、真实 400/700 字重、template/release/offline、默认 save/meta/Memory 写入和存档往返 |
| 同字节 exe/PCK QA 副本：visual | PASS_WITH_WARNINGS，111 checks，exit 0；真实鼠标开局、宅院唯一时钟、57 存货卡构建与存档往返，3 张 1280×720 窗口截图逐张目视 |
| 原包移出项目目录，分别 `-- --demo=title/post/inventory --shot=<本机绝对路径>` | PASS_WITH_WARNINGS，3 次 exit 0、3 张实际窗口截图目视；没有 QA 覆盖文件，不用开发引擎替代 |
| 原包默认渲染器启动（不传 `--rendering-method`） | PASS，Vulkan 1.4 / Forward+ / NVIDIA RTX 4060 Ti，标题截图及 exit 0；另三图使用 OpenGL Compatibility，区分记录 |

### 实际模板的测试限制

4.7.2 官方 release 不支持 `--path`/`--main-pack`，且会忽略 `--script`。第一次命令行探针没有执行，不能记通过；已改用正式文件哈希相同的独立 QA 副本，仅在副本旁放 `override.cfg` 和 QA 场景，选择测试入口。未修改 exe/PCK 字节、编译选项或正式游戏代码，正式包不带覆盖文件/场景/探针。可复现入口：

```powershell
powershell.exe -NoProfile -File tools/test_windows_release.ps1 -PackageDir build/windows-release -Only headless
powershell.exe -NoProfile -File tools/test_windows_release.ps1 -PackageDir build/windows-release -Only visual
```

每种模式都使用全新隔离用户目录。成功必须有完整完成标记、真实退出码与全部断言；未知错误不放行。现有 ObjectDB、CanvasItem RID、GL Texture、退出仍占用 resources 清理警告保留为 `PASS_WITH_WARNINGS`，不称零错误或已修复。正式原包另用既有演示入口检查渲染，演示模式不写玩家存档；不能把演示截图当成默认存档验证。

首个构建启动曾因从 PowerShell 7 `Start-Process powershell.exe` 继承模块路径而找不到 `Get-FileHash`，发生在导出前，旧包未动；改用正常 `powershell.exe -NoProfile -File ...` 调用后仅重跑该项成功，没有为验证放宽检查或新增哈希依赖。

### 体积实测

| 文件 | 078fa1f 便携包 | 本批独立候选包 |
|---|---:|---:|
| exe | 180,858,888 B | 109,170,176 B |
| PCK | 241,562,964 B | 241,580,016 B |
| exe + PCK | 402.853 MiB | 334.501 MiB |

两项合计减少 68.351 MiB（16.97%）；候选整个文件夹含说明/许可/来源共 350,767,680 B。字体、音频、纹理和 ICU 仍随包携带，不以缺资源换体积。最终包每项实际字节/哈希及源码 SHA 以 `package-provenance.json` 为准。旧文档「50–80 MB」「100 MB 上下」是历史预估，本批不沿用。随包读我还提供 [Godot 引擎及开源组件许可](https://godotengine.org/license) 链接。

证据保留在本机 `build/c2-qa/`，不将个人路径、运行存档或生成的 shader cache 提交仓库。无头与窗口探针使用同一个正式模板二进制；完整一轮真人游玩、独立机器无楷体/SmartScreen/杀软、签名/安装器及正式公开分发仍为 NOT RUN。

## 最终提交包及测试入口修正

源码 `c546819ce37f9c6988d0efd7a89de2f393ab0712` 已正常推送并核对远端，从该提交干净生成 `build/windows-release/`：exe 109,170,176 B、PCK 241,580,032 B；PE 六档图标/版本、目录逐文件来源与引擎许可链接复核 PASS。该提交 [CI](https://github.com/zhouqingyi1104/The-Survivor-s-Ledger/actions/runs/41993933327) 成功：运行器 20 项，fast 5/5（5 项均含既有退出清理警告），不代表 Windows 实体机矩阵或全量 full 已运行。

最终 WinPS5 测试入口第一次执行超时，没有完成标记，因此记 FAIL。已定位到旁置 `override.cfg` 使用 `Set-Content -Encoding UTF8` 在 WinPS5 产生 BOM（`EF BB BF`）；最小夹具证实 Godot 4.7.2 对该配置返回 OK 却忽略首节，造成 QA 场景未启动。改用 `.NET UTF8Encoding(false)` 显式写无 BOM 的 QA 配置/场景。修正只涉及 QA 启动器和此记录，不改正式 exe/PCK 或其已核对的来源。

修复后仅重跑 headless 失败项：**323 checks / exit 0 / PASS_WITH_WARNINGS**（`build/c2-qa/d201f4d898594dfda659ef8d68f45029/results.json`）。随后首次运行最终 visual：**111 checks / exit 0 / PASS_WITH_WARNINGS**（`build/c2-qa/ab37821dbf5549f69cb3570d8f8bd505/results.json`），实际标题、宅院 HUD/时钟和存货截图逐张目视；两模式前后全部原包与副本文件哈希一致。未修改的最终包也以默认 Vulkan/Forward+ 启动、截图、exit 0。只保留已列明退出清理警告，本次记录的试玩包来自 `c546819`，随后修正的是测试入口。后续试玩包的实际来源须查看其 `package-provenance.json`；11 月 14 日核对见 [57](57-playtest-gate-check.md)。

## 0.13.13 候选包（2026-12-02）

源码 `47ac86259d13701fed230ecb1ca45a61a7052cce` 以 release 模式干净生成 `build/windows-release-candidate/`，模板为 Godot 4.7.2.stable Windows x64 release。目录内 5 个交付文件已逐一复核大小与 SHA256，与 `package-provenance.json` 一致：

| 文件 | 字节 | SHA256 |
|---|---:|---|
| `劫余录.exe` | 109,176,320 | `98e48e28c79edbe17eae1a24b9baba122d14464cbecc1d7cf61bb2d81bb68cc3` |
| `劫余录.pck` | 267,775,004 | `8259d40629e730e7e4b7769f0cafa2fe2d4cee5db9978509ea7526e6b04550f4` |
| `读我.txt` | 1,770 | `696335bba629340d446b87eb644da9e221030989f2231cd57d33325eb83b4c9c` |
| `构建来源.txt` | 660 | `fdfbada1187cdede78bcf4b39bccba0999f6b8e2b1e89456cdcdf32f90eb1579` |
| `字体许可.txt` | 11,285 | `ce1320d6ea5fa2a32bb4378c29a030bb1c1cffb9b668a6531ec5f582c9b370de` |

PE 文件/产品版本均为 `0.13.13.0`。exe + PCK 合计 376,951,324 B（359.49 MiB），较 `c546819` 的 0.11 包（350,750,208 B / 334.50 MiB）增加 26,201,116 B（+7.47%）；增长来自其间玩法、数据与资源提交，本记录未逐项拆分。

本批未对新包重跑 `test_windows_release.ps1` 的 headless/visual 探针，也未在独立机器、无楷体环境验证；真人整局、签名、安装器与正式公开分发仍为 NOT RUN。包内不含 `371d160` 文案修正与 `d562852` 夹具修正，标题等界面仍显示旧称呼；下一候选应从最新提交重新构建。

## 0.14.0 试玩包（2026-12-16）

源码 `a68ed6368c0e41442157bf5dec991e88110e97f6` 以加密 `release` 模式及 `-WithFirstClear` 参数干净构建至 `build/first-clear-20261215/Windows-0.14.0/`，模板为 Godot `4.7.2.stable` 本机源码编译加密 Windows x64 模板。该包与此前早期预检包 `Windows-preflight-01`（`0de3de9`）及历史 0.13.16（`ce7044e`）彼此独立，旧包均未改动。

- **加密 PCK 审计：** `assert_release_pack.ps1` 通过（1,317 files, 260 compressed scripts, encrypted directory and every file verified）。
- **随包试读样本：** 构建期间于隔离目录实走留守、乘船、封阵路线（`first_clear_pacing` 2,186,765 checks / 0 failures，`branch_journey` 408,752 checks / 0 failures），生成并逐份哈希校验 `试玩卷/day-*.jyz` 共 37 份，均非空。
- **PE 与清单核对：** `劫余录.exe` 与 `runtime/劫余录.exe` 文件/产品版本均为 `0.14.0.0`；`读我.txt` 包含八项可动手练习与 37 份试读说明；清单内全部 43 个文件（6 项核心交付文件 + 37 份试玩卷）与目录实际文件逐一匹配，整包共 348,659,769 B（含 `package-provenance.json`）：

| 文件 | 字节 | SHA256 |
|---|---:|---|
| `劫余录.exe` | 60,928 | `c75082c8b79f3497301d58d3b92c943db3b7c63f5fe16a79161a283f13dd8001` |
| `runtime/劫余录.exe` | 68,163,072 | `0f655c202cccd2471e9d5e2f131458b17e27e8e60d8c907aef2282c11f525588` |
| `runtime/劫余录.pck` | 277,903,900 | `7ba5e373a25e0873584d6cf869daf9702cf901b5c285bc6ba160e736b741c95f` |
| `读我.txt` | 2,619 | `885b082bfd237ba9d87307893ca31b311024db74b73c194543fb261e204092b6` |
| `构建来源.txt` | 675 | `7fbe081b03b151c72bf10496057df67b82380ff3604f207649cbae7faf797d36` |
| `字体许可.txt` | 11,285 | `ce1320d6ea5fa2a32bb4378c29a030bb1c1cffb9b668a6531ec5f582c9b370de` |
| `package-provenance.json` | 13,894 | `94d1a95d4a52613e267cb341351ff624b9d1c4c7aeace9d11bf74d81526c237e` |

### 四档独立程序复验结果

| 模式 | 实测结果 | 证据路径 |
|---|---|---|
| `integrity` | `PASS`（0 warnings）：干净启动、重复启动、篡改 PCK 拒绝（65）、`runtime/` 与根目录 `override.cfg` 拒绝（65），目视核对 `title.png` | `build/c2-qa/20506d9b3e294a6cbd488ca3f42480b1/results.json` |
| `headless` | `PASS`（0 warnings）：451 checks，exit 0（28 表、59 贴图/57 Atlas、双字体 400/700、72 事件、默认存档往返与 `user://Memory.md`） | `build/c2-qa/ae184929b53f4f28b7790c48aff3e24e/results.json` |
| `visual` | `PASS`（0 warnings）：172 checks，exit 0（四难度卡片、标题鼠标开局、首日 08:00 离线决策、在途余程、宅院时钟、59 张存货卡与存档往返） | `build/c2-qa/31b9eaf0731a46d2ae678b08e8698ce0/results.json` |
| `journey` | `PASS`（0 warnings）：866 checks，exit 0（Forward+ 实窗、11 页手册、7 章 37 份试读列表与试读退回、逐一 `.jyz` 导入与状态核对），目视抽检 `day-000-handbook.png`、`day-000-shelf.png`、`day-000-forks.png`、`day-001.png`、`day-100-ending.png` | `build/c2-qa/71698660c6b842ec85b85e9efa91b04e/results.json` |

### 未验收边界（NOT RUN）

- 真人首通时长与趣味性验收（当前约 10 小时估算仅来自自动路线模拟）。
- 独立无开发环境 Windows 机器、无系统楷体环境及 SmartScreen / 杀毒软件表现。
- 代码签名、安装包制作与正式公开分发。
