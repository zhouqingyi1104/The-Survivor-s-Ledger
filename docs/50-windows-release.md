# 独立 Windows 程序

本次 [0.15.0 试玩包](#0150-试玩包2026-12-27) 的来源和验收在文末。第一次玩可从[玩家指南](player-guide.md)开始。早期版本的路径、体积和限制保留在各自日期下。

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

[验收脚本](../tools/test_windows_release.ps1) 每次在独立副本和全新用户目录里运行一项。以 `powershell.exe -NoProfile -File tools/test_windows_release.ps1 -PackageDir <干净包目录> -Only onboarding` 为例，最后一个参数可按下表替换。只有 `integrity` 直接检查玩家拿到的启动器，其余四项在引擎副本上挂载包外验收场景。正式包不能留有该场景或覆盖配置。

| 参数 | 用来检查什么 | 父进程限时 |
|---|---|---|
| `integrity` | 从启动器进入标题、选路与外出，检查重复启动日志，另测改动资源或添加覆盖配置时能否拒绝 | 每次进程 45 秒 |
| `headless` | 离线事件结算、表与资源、默认路径存档读回 | 45 秒 |
| `visual` | OpenGL 兼容模式下的年景、进城、行路、院内时钟和行囊 | 45 秒 |
| `onboarding` | 默认 Forward+，从「新开一卷」跟着指引走去米行、杂货铺，再带粮柴回家。点「再想想」后核对原存档 | 150 秒，另验点击到可用指引不超过 60 秒 |
| `journey` | 默认 Forward+，手册和试读书架，逐份导入并重新打开 52 份随包存档 | 330 秒 |

`onboarding` 保留初次进入的教学状态，三段赶路都由游戏自己走完。计时起点是向标题页发送鼠标输入前，终点是第一张进城指引可见且可点击。还要实际点中并抵达柜台。它不计玩家开始阅读前的等待，也不计根目录启动器的用时。开发用 portable 和控制台预设沿用原布局。下文按版本记录测试范围。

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

## 0.15.0 试玩包（2026-12-27）

玩法基线 `74ca0ae`。后续 `d0f922d08d828fc350b161a8521e55579160ae6b` 只修改 [tests/ui_smoke.gd](../tests/ui_smoke.gd)。两次提交的 [Offline rules 基线](https://github.com/zhouqingyi1104/The-Survivor-s-Ledger/actions/runs/52069425440) 和 [修正后 fast 检查](https://github.com/zhouqingyi1104/The-Survivor-s-Ledger/actions/runs/52088752934) 均通过。玩法、估时与真人试玩口径见[百日首通复核](64-first-clear-review.md)。

### 本机回归

Godot 4.7.2，Windows，临时副本使用隔离的用户目录。报告位于本机 `build/fc-20261226/reports/`，每批保留 `results.json`、导入和各项运行日志。测试入口为 [tools/run_tests.py](../tools/run_tests.py)。本次外层脚本 `build/fc-20261226/qa.py` 负责保留报告和回收临时工程。

1. `rc-full` 在 `74ca0ae` 上运行一次 `--tier full`。294 项 PASS，第 295 项 `ui_smoke` FAIL，余下 50 项 NOT RUN。原检查在合上夜战面板后等了三帧，院内时钟在恢复常速后可以自然前进。
2. `rc-fix1` 只运行 `--case ui_smoke`，实窗 PASS，无警告。先在「合上」回调结束时核对时刻、速度和本轮记录，再暂停重开并保留跨帧断言。原本「等下一轮」仍须精确停在第二轮锣响时。
3. `rc-tail1` 在 `d0f922d` 按首轮报告的 NOT RUN 名单和原顺序续跑 50 项，全部 PASS。三个报告按 ID 逐项核对，合计 345 个不同用例通过，其中 215 项无窗口、130 项实窗，最终通过的用例无警告。没有重跑整套测试。

首轮从工作区隔离复制了 2,613 个文件，逐个与 Git 树比对，110 个仅有换行差异，其余完全相同。工作区有文稿等其他改动，未进入测试快照。修正后的复测和续跑使用相同的输入，两份清单与首轮唯一区别为 `tests/ui_smoke.gd`。

| 报告 | 输入清单摘要 SHA-256 |
|---|---|
| `rc-full/results.json` | `269a02a80348b02cd9d102f7f1e8c652c365ba5866389bb590ca3498f5784b30` |
| `rc-fix1/results.json`、`rc-tail1/results.json` | `9e1a06a9f73d967577d972639332990e5d20b7aa61d1c7dd1a1c4af947380250` |
| `rc-frame1/results.json` | `26626af2736a0d451084ef2c0ea2ffac51a61b0e5d31a8bfcf17076c4bd1536f` |

### 重复启动时发现的首帧错误

第一次在隔离目录调用 Windows PowerShell 5.1 时，继承了不匹配的模块路径，找不到 `Get-FileHash`，未运行游戏。后续仅给验收子进程设置 5.1 自己的模块路径。机器和用户的设置保持原样。

来源为 `d0f922d` 的候选成品判定 **FAIL**。旧版 `integrity` 返回 PASS，但只检查了首次启动的日志。复看 `package-integrity-ps51/explore_pick.stderr.log` 和 `explore.stderr.log`，两次都出现了重复连接 `frame_post_draw` 的错误。虽然能截图，最新一屏的慢首帧可能漏计，影响刚换景就关窗时的收尾。

[430b0f7](https://github.com/zhouqingyi1104/The-Survivor-s-Ledger/commit/430b0f709858bfe284bcd89f4477986a7335925a) 在同一帧只保留一次监听，绘制结束时采用最后一屏的起始时间，离场时解除未触发的监听。[验收脚本](../tools/test_windows_release.ps1) 同时检查标题、选路、外出和干净对照的标准输出及错误输出。刻意修改包的三次拒绝仍须返回 65。

- `rc-frame1` 针对 `audio_session` 实窗复测，38 项断言全部通过。与 `rc-tail1` 相比，快照仅更改 `scripts/ui/main.gd` 和 `tests/audio_session.gd`。两个文件都与修复提交相符。没有在该提交上重新执行全量。
- 验收脚本单独在 Windows PowerShell 5.1 回放旧日志，正确拦截二次启动错误。另用 66 个样例检查各输出流的错误、警告、空日志和预期拒绝。[远端 Offline rules](https://github.com/zhouqingyi1104/The-Survivor-s-Ledger/actions/runs/52092187868) 的 fast 作业通过。

### 新手开局和退出试读

- [78369b7](https://github.com/zhouqingyi1104/The-Survivor-s-Ledger/commit/78369b7f262f02363adecc0183dbfc0d7f49e1a5) 把四档开局的家底、消耗与两夜的来敌数放在同一张表里。预览和新局共用取整规则。与 `430b0f7` 对照，难度表仅四句说明有改动。
- [464e99f](https://github.com/zhouqingyi1104/The-Survivor-s-Ledger/commit/464e99f02361065473913149d0cd54543ac6461e) 修复了合上试读后立刻续写时，上一卷的回执出现在院里的问题。存档错误仍然能跨页提醒。成品验收增加一项对续写首屏的检查。
- [8e30f3f](https://github.com/zhouqingyi1104/The-Survivor-s-Ledger/commit/8e30f3f1020241ec3c122e2c8c00510a8cf8d570) 只改两个成品验收脚本，加入 `onboarding`。先在上一版候选 `430b0f7` 的副本上验证，首轮 99 项通过，但标题截图时字迹尚浅。等到标题完全显现后再拍，并核实米钱 600 文、柴钱 120 文和到家时辰。第二轮 103 项通过，从发送点击到指引可用 15.99 秒。两份脚本与本次提交内容相同。

`difficulty-clarity-1` 的 `difficulty_ui` 因改写难度说明时漏掉逗号而失败。修复后用 `difficulty-clarity-2` 单独复测，通过 1,631 项检查。另在 Forward+ 下查看了书生和趟子手的两张实窗截图。随后在 `opening-tail1` 中接续此前未运行的 5 项和试读相关的 3 项。全部 PASS，无警告。

| 用例 | 观察结果 |
|---|---|
| `opening_rules`、`opening_integration` | 688 和 61 项检查通过 |
| `quick_start`、`title_input` | 快速开局 91 项通过，鼠标从标题到身份页，键盘选暖冬进城，另查结算页操作 |
| `sim_test` | 16 项完成，135 行日志与 `rc-tail1` 中同名文件逐字节相同 |
| `reading_room`、`toast_merge`、`reading_room_ui` | 10,391、27、2,284 项检查通过，包含试读未动原档、回执只在本页显示和正式提示跨页保留 |

两次通过的测试快照均含 2,613 个文件，摘要 `f2949fa5bf18cc25ee09d3a96852da0f90ffc734c0ac55a5f6c3697df4e612aa`。相对 `rc-frame1` 的 10 处文件变化与 `464e99f` 一致，其中 `state.gd` 和 `game.gd` 的工作区文件含 CRLF，比较时按 Git 文本规则统一换行。上述两项界面改动共用这一份输入。[最新 Offline rules](https://github.com/zhouqingyi1104/The-Survivor-s-Ledger/actions/runs/52098500326) 的 fast 作业通过。仓库启用了同分支自动取消，`78369b7` 和 `464e99f` 的两次远端运行被后续提交取消。

### 首帧退出时的音频回收

`8e30f3f` 的 `headless` 通过 479 项。用根目录启动器验证 `integrity` 时，三个受改动的副本都按预期拒绝启动，但干净的无窗口对照进程退出时报告四个对象泄漏、两个资源仍在使用。结果为 **PASS_WITH_WARNINGS**。在隔离的包副本上用 `--headless --quit --verbose` 复现，指向标题页的同一条 Ogg 音频流。记录见 `package-integrity-015/control.stderr.log`、`fast-quit-015/control-verbose.log`。

[2e476ec](https://github.com/zhouqingyi1104/The-Survivor-s-Ledger/commit/2e476ec1ef4228794ade75b51b5ccf8cdf86135c) 把初次标题的播放延后到第一帧完成。首帧内切到别页、重画标题或关场时，先取消之前登记的播放。没有修改原音频、音量、验收限时和退出警告的判定。

- `audio-drain1` 在 Windows 上单独跑了 `audio_session` 与 `night_music`。实窗通过 40 项，无窗口通过 10 组共 217 项。隔离源码另跑一次 `--headless --quit --verbose`，退出码 0，日志没有加载标题曲或报告泄漏。测试使用 Dummy 输出，未做真人听审。
- 快照摘要 `cb5e3c08c2d07313b90abbf9bcb4d6474bfbf69906fb5eee5464064a0c8da81c`。相比 `opening-tail1` 仅多出两份成品验收脚本的改动和上述三个音频实现、测试文件的改动。[该提交的 Offline rules](https://github.com/zhouqingyi1104/The-Survivor-s-Ledger/actions/runs/52100548567) fast 作业通过。

### 本次交付的构建

以下为本机构建时的命令，执行时输出目录还不存在。复现时请把 `$package` 换成一个空闲的新路径。本次使用提交 `2e476ec` 和已有的 Godot 4.7.2 专用模板，输出独立于 0.14.0。

```powershell
$version = "2e476ec1ef4228794ade75b51b5ccf8cdf86135c"
$package = "build/fc-20261226/delivery/Windows-0.15.0"
powershell.exe -NoProfile -File tools/build_windows_clean.ps1 -Commit $version -Mode release -WithFirstClear -OutDir $package
```

- 本机 `clean-release-0-15-audio.txt` 记录了 1,506 个加密 PCK 条目与 352 个压缩脚本的校验结果。生成试读存档时重新走完留守、乘船和封阵路径，`first_clear_pacing` 与 `branch_journey` 分别通过 2,188,676 和 408,096 项检查。
- 根目录启动器与 `runtime` 中的游戏引擎 PE 文件版本、产品版本均为 `0.15.0.0`。成品目录 59 个文件共 350,254,241 字节，含 52 份试读、两个程序、PCK、读我、字体许可、构建来源和清单本身。清单记录另外 58 个文件，验收时另算清单自身摘要。
- 成品与较早的候选 `430b0f7` 的 52 份试读按 JSON 字段复核。差异仅涉及导出时间、轮回编号、导演会话编号以及三位街坊的计划编号。家庭物资、行动、日次、剧情和选择均一致。

整包比 0.14.0 多 1,594,472 字节。试读从 37 份增到 52 份，多 1,046,185 字节。下列摘要属于这一次本机构建。独立图解和估时页位于同级目录，ZIP 内只收录可直接运行的 59 个文件。

| 相对 `build/fc-20261226/delivery/` 的文件 | 字节 | SHA-256 |
|---|---:|---|
| `Windows-0.15.0/劫余录.exe` | 60,928 | `9c06915cf32cf677180a2b6bb062222750534b24ebe4ee6921ce4d342b04c9be` |
| `Windows-0.15.0/runtime/劫余录.exe` | 68,163,072 | `619cbde426d448d51f7929f012fa46317d28a61d25f245a7694ed3a390dfed1b` |
| `Windows-0.15.0/runtime/劫余录.pck` | 278,447,804 | `c50d0e5d6377eeb083fe5d09502346aa33f61044907dbb743d3220210048d859` |
| `Windows-0.15.0/package-provenance.json` | 17,676 | `3058261386b07b1060157a598b828eb92d8da4feea6a1f668dd3205edefd89de` |
| `劫余录-0.15.0-Windows.zip` | 304,521,993 | `e39aa8c6776efd3465ce48856ab73ec3cd671e2cba6a4db53afc71be59f23e79` |

ZIP 逐项校验 CRC、文件名、解压大小和 SHA-256。另解压到路径含「中文 试玩」的全新目录，用隔离的用户配置运行根目录启动器的 `--demo=title`，未指定渲染器。实测 Forward+，标题截图 1280 × 720，15.236 秒退出，退出码 0。启动前后 59 个文件一致。该截图有[演示专用的旧世数值](../scripts/dev/demo.gd)。新档请看下表 `onboarding` 的 `01-title.png`。记录见 `unzip-launch-015/summary.json`。

### 成品测试

以下是 [Windows 验收脚本](../tools/test_windows_release.ps1) 的五个独立入口。本次在项目内创建临时目录，放入与提交逐一比对过的脚本，传入成品绝对路径。每次使用全新游戏副本和用户目录。核对原包和副本的文件清单后保存证据，移除本轮临时目录。下列命令可从项目根目录分别执行。报告列均相对本机 `build/fc-20261226/reports/`，各目录下有 `results.json`。

```powershell
$package = (Resolve-Path -LiteralPath 'build/fc-20261226/delivery/Windows-0.15.0').Path
powershell.exe -NoProfile -File tools/test_windows_release.ps1 -PackageDir $package -Only integrity
powershell.exe -NoProfile -File tools/test_windows_release.ps1 -PackageDir $package -Only headless
powershell.exe -NoProfile -File tools/test_windows_release.ps1 -PackageDir $package -Only visual
powershell.exe -NoProfile -File tools/test_windows_release.ps1 -PackageDir $package -Only onboarding
powershell.exe -NoProfile -File tools/test_windows_release.ps1 -PackageDir $package -Only journey
```

| 模式 | 结果 | 实测范围 | 报告 |
|---|---|---|---|
| `integrity` | PASS | 启动器标题、选路、外出三张截图。干净对照退出码 0。改动 PCK、根目录或运行目录放入覆盖配置，三次各返回 65 | `package-integrity-release` |
| `headless` | PASS | 479 项，包含离线事件与默认存档读写 | `package-headless-release` |
| `visual` | **FAIL** | OpenGL 全新用户目录。45 秒内已取得标题、年景、首日事件和在途余程四张截图，未等到院内时钟、行囊和完整结束标记 | `package-visual-release` |
| `onboarding` | PASS | 103 项、6 张截图。Forward+，从点击「新开一卷」到城里指引可操作 15.079 秒。买米 2 斗、买柴 3 捆、回家卸货，试算第一夜再返回，核对未改存档 | `package-onboarding-release` |
| `journey` | PASS | 1,092 项、57 张截图。Forward+，手册、拼门牌、岔路与试读返回，逐份导入并重新读回 52 份随包存档 | `package-journey-release` |

四项通过的进程均正常结束，无警告。另用干净启动器执行 `--headless --quit --verbose`，退出码 0，没有加载标题曲或报告资源泄漏，见 `fast-quit-release/control-verbose.log`。目视抽查了标题、年景、米行、收工、外出、手册、试读退出后续写第一日等画面。

### OpenGL 首次连续换景超时

在同机 RTX 4060 Ti 上，用相同的[画面检查脚本](../tests/windows_release_probe.gd)和 45 秒进程限时，分开核实下面两种情况。补测均以原成品的隔离副本运行，未改动交付文件。两次都有 6 张实窗截图、172 项检查通过，退出码 0，无警告。包含返程后的院内时钟和 59 张物资图卡。上述 OpenGL 冷启动项仍然是 **FAIL**。

| 另行测量的情况 | 进程用时 | 报告 |
|---|---:|---|
| Forward+，全新用户目录 | 38.049 秒 | `probe-forward-release/report.json` |
| OpenGL，同一隔离用户目录已用根目录程序依次演示标题、进城、宅院、外出和进城，留有图形缓存，无存档 | 16.741 秒 | `profile-compat-release/report.json` |

另做同机诊断。旧版 `a68ed63` 和新版 `2e476ec` 的引擎代码段相同，画面用例的点击、截图与往返逻辑相同。各用对应版本的脚本和全新目录运行，均在 45 秒处触发超时。每隔约半秒记录缓存文件数，第 47 份场景缓存分别出现在约 44.9 和 43.9 秒。另在副本临时关闭图形缓存仍超时，交付版保留缓存。记录见 `measure-compat-control014`、`measure-compat-1` 与 `measure-compat-write-cost` 下的 `measure.csv`。这组数据不足以定位到单个材质，也不能推出固定的玩家等待时长。

**未验收范围** 包括真人盲玩、真人首通时长与重复感、音响听感、其他机器与显卡、无系统楷体环境、数字签名、安装器和正式分发。本机选择默认画质可以从新档进入并走完第一车。首通估算与实测记录方法见[百日首通复核](64-first-clear-review.md#判断有没有达到十小时)。
