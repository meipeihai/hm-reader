# harmony-reader（HarmonyOS 离线阅读器 · API 26）

> 面向 HarmonyOS（targetSdkVersion 26.0.0，向下兼容 6.0.1 / API 21）的**离线优先 EPUB / TXT / PDF 阅读器**，基于 [元知 Origo X 鸿蒙开源版](https://github.com/miloquinn/origo-x-harmonyos)（AGPL-3.0）二次开发的**个人自用修改版**，非官方发行版。无书源、无在线书城、无统计与广告 SDK；默认全离线运行，仅提供默认关闭、需用户显式开启的 WebDAV 加密云同步。全应用统一纸墨视觉并支持 5 套界面主题预设与自定义三色配色、自定义应用与阅读页背景图及透明度、液态玻璃透明度、自定义应用名称与图标。

[![License: AGPL v3](https://img.shields.io/badge/License-AGPLv3-blue.svg)](LICENSE)

## 核心特性

### 1. 离线优先，隐私为本

- **最小权限，默认离线**：`module.json5` 仅申请 `ohos.permission.INTERNET`（可选 WebDAV 云同步）与 `ohos.permission.FILE_ACCESS_PERSIST`（文件夹导入持久授权）两项权限；全仓唯一网络入口是 `core/sync`（用户显式配置的 WebDAV 云同步，默认关闭），其余源码禁止网络请求与 `request.downloadFile`，无在线字体下载。固定版式 EPUB 由系统 `Web` 组件离线渲染自包含页面，已关闭 JavaScript、DOM 存储、文件访问与网络加载。
- **书籍原文不出设备**：书籍、封面、字体仅保存在本机应用私有目录，不随云同步上传；不嵌入统计 SDK 与广告 SDK。
- **隐私书架**：可选 4–8 位离线 PIN 锁，仅保存加盐 PBKDF2-HMAC-SHA256 摘要，不保存明文；连续失败有冷却保护，退后台自动上锁；启动时需要解锁。
- **本机加密备份**：可选口令以 AES-256-GCM 加密 ZIP 备份（当前格式 `DGENC2`：16B 盐 + PBKDF2-HMAC-SHA256 密钥派生 + IV(12) + ciphertext + authTag(16)，旧版 `DGENC1` 文件仍可解密恢复），口令不保存；同时支持 Markdown / JSON 笔记导出。
- **可选 WebDAV 加密云同步**：默认关闭；你自行填写 WebDAV 地址与凭据后才启用。同步内容为端到端加密（口令不出本机）的阅读进度、书签与笔记，书籍原文不上传；无任何私有后端服务。

### 2. 全应用统一纸墨主题（5 套预设 + 自定义配色 + 跟随阅读主题）+ 自定义背景与应用形象

| 预设 | 名称 | 视觉基调 |
| --- | --- | --- |
| `paper` | 纸墨金（默认） | 暖米纸面 + 白卡片 + 橄榄金强调 + 墨色文字 |
| `snow` | 素白 | 冷白纸面 + 极淡墨线与灰金强调 |
| `celadon` | 青瓷 | 淡青瓷纸 + 竹青强调 |
| `rose` | 胭脂 | 暖粉纸 + 胭脂强调 |
| `night` | 夜墨 | 深墨纸 + 暖金强调，适合夜间 |

- 同一套纸墨令牌（`core/theme/PaperInk.ets`）同时驱动阅读设置面板、工具栏、目录，并通过 `applyPaperPalette` 投射到全应用 `Palette`：首页、书库、我的、统计与全部二级页面随主题即时重绘，无需重启。深浅色模式切换时自动派生对应的深色纸面变体（`paperDarkVariant`），强调色与按钮文字色按 WCAG 对比度计算（`onAccent` 始终 ≥ 4.5:1，三级文字 ≥ 3:1–7:1）。
- **自定义配色**：在主题选择器中任选界面底色、强调色、文字色三组色块，选色即实时预览整个界面；「应用自定义」保存到 `reader_chrome_theme_v1`，可随时「恢复纸墨金」。
- **跟随阅读主题**：开启后界面主题随阅读页护眼主题自动同步（取阅读主题的纸面、金色与墨色）；关闭后使用固定预设或自定义配色。
- 统一入口：「我的 → 外观与主题 → 应用主题」与「阅读设置 → 背景 → 界面主题」共用同一选择器（`core/widgets/theme/PaperThemePicker.ets`）。
- **视觉收敛**：全应用移除投影与非阅读页的霓虹渐变，改以 hairline 与纸面色阶分层；卡片圆角 20vp、面板 28vp，标题加字距；小控件触摸区统一 ≥ 44vp 并补充无障碍标签；宽屏下首页与「我的」采用双栏布局。旧版 14 套应用主题 ID 保留在 `core/theme/AppThemes.ets` 中做兼容映射（自动归入最接近的纸墨预设）。
- **自定义主题背景**：在「我的 → 应用形象 → 主题背景」选择本机图片（自动压缩为 2048px JPEG 存入私有目录），并可实时调节 **背景不透明度 10%–100%**；首页、书库、我的与所有二级页面统一透出，无图片时自动回退主题纯色与柔光。
- **自定义应用名称与图标**：最多 12 个字符的名称 + 本机图片图标（裁切为圆角方形，512px PNG），即时应用于「我的」顶卡、关于页、启动协议页、隐私锁与导出文件名。桌面图标与名称属于安装包资源，HarmonyOS 不允许应用在运行时改写；页内已明确提示，并提供 `scripts/apply-brand.py` 在构建前重写桌面图标与名称。
- **液态玻璃透明度**：在「外观与主题 → 视觉材质」和「阅读设置 → 背景」均可调节玻璃不透明度（10%–95%），并联动模糊半径、饱和度、亮度与顶部高光；拖动即时预览顶栏、底部工具栏、设置面板与采用模糊材质的界面；关闭液态玻璃时回退纯色表面。
- **首次欢迎过渡**：安装后首次进入只播放一次约 1.5 秒的「欢迎使用」淡入/缩放动画（应用图标 + 名称），不再弹出开发者信件；按版本记录已显示状态，失败不阻塞启动。
- **进入即阅读**：每次打开书籍直接呈现干净正文（顶栏、工具栏与阅读设置全部收起），点击屏幕中部或轻触设置入口才显示；`onShown` 会复位所有弹层状态。
- **界面主题与阅读主题分工**：界面主题（纸墨预设 / 自定义 / 跟随）控制整个应用外壳与阅读工具栏；正文护眼配色仍由 `ReaderThemes` 独立控制（18 套预设 + 最多 24 套自定义主题），选择「跟随阅读主题」时界面会随正文主题联动。
- 入口：「我的 → 外观与主题 → 应用主题」；玻璃材质在 API 26+ 使用系统沉浸光感，旧版本自动降级。

### 3. 本地阅读与排版

- **多格式**：本地导入 TXT、EPUB（EPUB 2 / EPUB 3，支持可展开 / 收起的多级目录树、扩展 CSS（复杂选择器、属性与结构伪类、`@media`、`@import`、盒模型、行高 / 字距 / 断词 / 文本变换 / 字体族）、最多 16 个内嵌字体（TTF / OTF / TTC / WOFF1，支持 IDPF 与 Adobe 字体混淆还原）、行内粗斜体 / 上下标 / 下划线、脚注弹层与章内跳转链接、有序 / 无序列表、表格、分隔线与 SVG / 栅格插图；固定版式书按每页原始视口离线 Web 渲染并等比适配，翻页 / 目录 / 进度由原生接管；窄屏表格可横向滚动、分页续页自动重复表头；封面页整页居中显示；未手动调整排版时按窗口与书籍图片占比自动适配左右 / 上下边距；支持网格表格横滚、目录折叠状态按书记忆；宽屏横屏自动双页并排）与 PDF（系统 `@kit.PDFKit` 原生渲染与标注）；按原文件 SHA-256 去重，单文件上限 96 MiB。
- **翻页与自动阅读**：上下滚动、水平滑动、覆盖翻页、**仿真翻页**与按真实分页推进的自动阅读（1x / 2x / 3x，手动翻页自动暂停）。仿真翻页采用真卷页：当前页与相邻页在屏幕外的离屏快照层缓存为位图，再用 Canvas 逐帧合成折线、镜像纸背、纸面渐变与投影，跟手拖动、继承松手速度；屏内始终只绘制一张真实页，自定义背景图不会与相邻页文字叠加；快照不可用时自动回退覆盖动画。
- **排版与字体**：默认书籍化排版（首行缩进 2 字符、两端对齐、1.8 倍行距、默认 18fp 正文字号）；解析结果写入私有磁盘缓存，再次打开同一本书直接读取缓存、同一进程内命中内存热缓存，不重复解码与跨线程回传全文；旧版本保存的平铺排版偏好会在升级后自动迁移一次；字号、字重、行距、段距、字间距、上下边距独立调节。内置**霞鹜文楷**与**思源宋体**两款开源字体，另有系统字体与本机导入 TTF / OTF（≤ 32 MB），EPUB 可单独指定字体；界面字号支持「小 / 标准 / 大 / 特大」四档全局调节，阅读页正文字号独立可调。
- **阅读页自定义背景**：在「阅读设置 → 背景」选择本机图片（压缩为 2048px JPEG 存入私有目录），可调节背景透明度（10%–100%），文字仍沿用当前阅读主题的配色；滚动与翻页模式均透出背景，未设置时显示主题纯色。
- **阅读设置面板**：背景 / 文字 / 段落 / 页面 / 翻页五页统一使用应用外壳主题与 `SettingsGroup` 风格卡片，仅主题色卡与文字预览使用阅读配色；46vp 胶囊页签、紧凑步进 + 细滑杆、`SLIDE_ONLY` 防误触；面板高度按内容自适应（`FIT_CONTENT`），短页签不再出现大片空白。
- **统一阅读边距**：`ReaderInsets` 统一分页、页视图、滚动模式与底部状态栏的上下避让；状态栏槽位含独立呼吸间距、页底测量安全余量 8vp、最小底部避让 16vp，下边距按当前行高半行步进，安全区变化时重新分页并保持阅读位置。分页测量以 vp 传入字号（避免系统字体缩放与正文 `maxFontScale(1)` 不一致），计入列表符号、引用边框、行内字号缩放与表格逐格换行；`ReaderPageTuner` 读取叶视图真实排版高度，溢出时收紧预算、整页留白过多时放宽预算，并在同一排版签名下记住校准值。
- **图片查看**：点击 EPUB 插图打开全屏放大查看器，支持捏合与双击缩放。
- **笔记与统计**：书签、划线与想法笔记中心、正文搜索、系统离线朗读（CoreSpeechKit）；正文选字后可直接高亮 / 下划线 / 写想法并在分页与滚动正文中回显，朗读按句高亮跟随并自动翻页，支持 15 / 30 / 60 分钟定时停止；真实前台阅读时长、连续天数、每日目标与 24h 热力图。
- **导入与备份容量**：单书导入上限 96 MiB；整库备份 / 恢复上限 400 MB，EPUB ZIP 支持 ZIP64，单条目上限 64 MB、展开上限 512 MB、最多 20000 个条目。
- **设备适配**：手机、平板与 `2in1`；支持全屏 / 分屏 / 悬浮窗（`supportWindowMode`）；宽屏响应式多列书库。

### 4. 书库管理

- **排序与筛选**：9 种排序（最近阅读 / 最近导入 / 书名 / 手动 / 作者 / 进度 / 字数 / 大小 / 系列）+ 升降序切换，偏好持久化；筛选含全部 / 电子书 / 在读 / 已读完 / 想读与标签交叉过滤。
- **批量操作**：整理模式批量多选——全选、上移下移、批量标记想读 / 在读 / 读完、移出分组、批量导出原文件。
- **分组**：分组名 + 6 色色板、按 EPUB 系列元数据一键整理入组、组内手动排序。
- **回收站**：移除书籍保留 7 天（上限 50 本），可恢复（进度与分组原样）或彻底删除 / 清空；启动自动清理过期文件。
- **信息与维护**：书籍详情含文件大小 / 导入时间 / 分组 / 来源，可编辑书名 / 作者 / 系列；EPUB 支持重新提取元数据；同名同作者导入给出疑似重复提示；一键清理文件已丢失的失效记录。

---

## 工程架构

详见 [ARCHITECTURE.md](ARCHITECTURE.md)、[CORE_FEATURES.md](CORE_FEATURES.md) 与 [DESIGN.md](DESIGN.md)。源码位于 `entry/src/main/ets/`，严格单向分层：

```text
entry/src/main/ets/
├── entryability/   UIAbility 生命周期、窗口沉浸式避让
├── app/            应用环境 (AppEnv)、版本元信息 (AppInfo) 与启动编排 (AppStartup)
├── core/           基础设施层（禁止反向依赖 features）
│   ├── backup/     本机书库 ZIP、AES-256-GCM 加密封套、清单校验与合并恢复
│   ├── content/    正文替换净化规则
│   ├── files/      有界文件读写与编码识别
│   ├── fonts/      纯离线字体目录、TTF/OTF 校验与本机导入
│   ├── help/       首次欢迎过渡持久化
│   ├── legal/      离线协议与同意门禁
│   ├── library/    书库、TXT/EPUB 解析、分组与回收站、阅读器模式
│   ├── privacy/    隐私书架 PIN 锁（仅存加盐 PBKDF2 摘要）
│   ├── reading/    阅读统计账本、每日目标与划线笔记
│   ├── router/     全局 NavPathStack 路由表
│   ├── sync/       本机缓存清理与可选 WebDAV 云同步（默认关闭，全仓唯一网络入口）
│   ├── theme/      纸墨主题（PaperInk/PaperThemeStore）、统一 Palette、旧 AppThemes 兼容映射、18 套阅读主题、玻璃材质、尺寸令牌与 ThemeStudioStore
│   └── widgets/    跨模块纯 UI 组件
└── features/       业务模块（按领域隔离，禁止横向互引）
    ├── help/       新手教程、关于与支持
    ├── home/       首页阅读仪表盘
    ├── legal/      协议门禁与离线正文
    ├── mine/       我的与设置索引
    ├── notes/      划线笔记中心
    ├── privacy/    PIN 解锁浮层
    ├── reader/     TXT / EPUB / PDF 阅读器、离屏快照真卷页、自动阅读与图片放大
    ├── settings/   外观与主题、应用形象与背景、字体、布局、隐私锁、数据与备份、缓存
    ├── shelf/      书架、分组整理与书籍详情
    └── stats/      阅读统计与 24h 热力图
```

---

## 构建与运行

### 环境要求

- **DevEco Studio 26.x**（HarmonyOS SDK **API 26 / targetSdkVersion 26.0.0**，最低兼容 **HarmonyOS 6.0.1 / API 21**）
- **Node.js 22+**（运行本地单测、架构护栏与发布契约校验）

### 1. 命令行构建

macOS / Linux：

```bash
source env.sh
ohpm install
hvigorw assembleHap --no-daemon
```

Windows（PowerShell）：

```powershell
. .\env.ps1 -DevEcoHome 'E:\Program Files\Huawei\DevEco Studio'
ohpm.bat install
hvigorw.bat assembleHap --no-daemon
```

发布版（启用属性混淆）：

```bash
hvigorw assembleHap --no-daemon -p buildMode=release
node scripts/release-contracts.cjs --verify-cache
```

产物位于 `entry/build/default/outputs/default/`。交付包 `entry-default-unsigned.hap` 为**未签名 HAP**；用户需自行配置签名后再安装。

### 2. 自行签名与安装

本仓库**不包含任何签名证书或私钥**，`build-profile.json5` 中 `signingConfigs: []` 保持为空。

- 方式 A：用 DevEco Studio 26.x 打开源码目录，使用自己的华为开发者账号配置 Automatic / Debug Signing（不要把签名密码提交进受 Git 跟踪的文件）。
- 方式 B：将 Hvigor `signingConfigs` JSON 数组保存在仓库外部文件（默认读取 `~/.ohos/config/duskglow-debug-signing.json`，或通过环境变量 `DUSKGLOW_HARMONY_SIGNING_FILE` 指定路径），[hvigorfile.ts](hvigorfile.ts) 会在构建时自动注入。

安装并启动示例：

```bash
hdc install entry/build/default/outputs/default/entry-default-signed.hap
hdc shell aa start -a EntryAbility -b com.duskglow.reader
```

### 3. 自定义桌面名称与图标（构建时，可选）

HarmonyOS 不允许普通应用在运行时改写桌面启动器的名称与图标，因此「我的 → 应用形象」里的自定义只作用于应用内界面、导出文件名与备份说明。若需修改**桌面**显示，请在打包前运行脚本把图标与名称写入资源，再重新构建：

```bash
python3 scripts/apply-brand.py --icon ./my-icon.png --name "我的书房"
hvigorw assembleHap --no-daemon -p buildMode=release
```

脚本依赖 Python 3 与 Pillow（`pip install pillow`），会自动：

- 从任意比例图片生成 1024×1024 的 `background.png`（虚化底图或透明 Logo 的均色底）、`foreground.png`（圆角前景，留透明边距）与 `app_icon.png`（启动页合成图），写入 `AppScope/resources/base/media/`；
- 同步 `AppScope/resources/base/element/string.json` 的 `app_name` 与 `entry` 各语言目录的 `EntryAbility_label`；
- 也可只传 `--icon` 或只传 `--name`。若不想使用脚本，也可手动替换上述资源与字符串后重新打包。

---

## 质量校验与测试

提交或修改代码前请确保以下全部检查通过：

```bash
node scripts/check-oss-hygiene.cjs          # 开源安全与敏感信息扫描
node scripts/check-brand-hygiene.cjs        # 竞品词、官方宣称与上游品牌越界检查
node scripts/check-architecture.cjs         # 分层依赖、函数/文件预算、禁止网络入口
node scripts/release-contracts.cjs          # 发布混淆与序列化字段契约（412 字段）
node scripts/release-contracts.cjs --verify-cache
node --test tests/*.test.cjs                # 本地单元与契约回归
```

一键校验：`node scripts/verify.cjs` 依次运行单测与四项护栏；`node scripts/verify.cjs --build` 追加 `assembleHap`；`--only reader` 只跑文件名含 `reader` 的测试；`--deveco "<DevEco Studio 目录>"` 指定工具链位置。

大书性能基线：`node scripts/book-perf-baseline.cjs --megabytes 50`（50 MB 合成书解析/首页/翻页/跳转耗时与内存预算，未达标退出非 0）。

当前基线：291 项单测全部通过；架构护栏只允许 `core/sync`（可选、默认关闭的 WebDAV 云同步）使用 `http.createHttp` / `@kit.NetworkKit`，其余源码禁止网络入口与 `request.downloadFile`。

---

## 开源许可与致谢

- 本项目源代码基于 [**GNU Affero General Public License v3.0 (AGPL-3.0-only)**](LICENSE) 开源；保留 [元知 Origo X 鸿蒙开源版](https://github.com/miloquinn/origo-x-harmonyos)（作者 miloquinn）的上游版权、许可证与致谢声明。修改部分同样以 AGPL-3.0-only 发布，修改说明见内置《免责声明与开源说明》。
- 本应用为**个人自用修改版**，与上游作者及官方渠道无隶属、合作或授权关系，按“现状”提供且不附带任何明示或默示担保；完整声明见应用内「协议与隐私 → 免责声明与开源说明」及 `entry/src/main/resources/rawfile/legal/documents.json`。
- 欢迎通过 [GitHub Issues](https://github.com/miloquinn/origo-x-harmonyos/issues) 与 [Pull Requests](CONTRIBUTING.md) 参与改进；外部 PR 需阅读并同意 [CLA.md](CLA.md)。
- 致谢 [OpenHarmony / HarmonyOS](https://www.openharmony.cn/) 与 SIL Open Font License 1.1 开源字体项目（许可证文本见内置法律文档）。
