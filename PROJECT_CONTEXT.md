# harmony-reader 项目上下文与后续修改指引

> 记录时间：2026-12-29（GMT+8）。本文档用于跨会话保留开发上下文，后续做功能增改、UI 调整或重新编译 HAP 时先读此文档。

## 1. 项目身份与用户已确认的决策

| 项目 | 内容 |
|---|---|
| 软件名称 | **harmony-reader**（HarmonyOS） |
| 包名 / 版本 | `com.duskglow.reader`，`vendor: duskglow`，`versionName: 0.7.3`，`versionCode: 11` |
| 体验目标 | 纯本地、无广告的 HarmonyOS 原生阅读器（仅参考通用交互模式，不包含任何第三方品牌标识） |
| 开源底座 | [miloquinn/origo-x-harmonyos](https://github.com/miloquinn/origo-x-harmonyos)（元知 Origo X 鸿蒙开源版，AGPL-3.0-only），个人自用修改版，保留上游版权 / 许可 / 致谢声明 |
| 合规声明 | 内置《免责声明与开源说明》（个人自用、非官方、无担保、AGPL 义务、字体许可、商标与用词声明）；`scripts/check-brand-hygiene.cjs` 禁止竞品词与官方宣称 |
| 用户确认范围 | **P0~P2 全量对标** + **「暮色电光」UI 风格** + **元知 Origo X 底座** + **命令行编译 HAP** |
| 用户后续明确要求 | **三类问题全部修改**；**删除书源功能，仅作为单机使用**；**新增三个可自由切换的软件主题**；**未签名问题暂不影响，用户后续自行签名**；**0.5.0：补充个人自用免责声明与上游 AGPL 条例、清理不该出现的品牌词、重构「我的」页、支持自定义主题背景与透明度、自定义应用名称与图标、全部页面按钮适配主题**；**0.6.0：重做阅读设置五页（更高玻璃面板、46vp 页签、44vp 步进、滑块仅拖动以防误触）、阅读页自定义背景图与透明度、液态玻璃透明度选项、构建期桌面图标/名称脚本 `apply-brand.py`**；**0.6.1：默认桌面图标更换为海盗猫自拍分层图标，协议版本升至 `2026-12-29.6`**；**0.7.2：修复文件夹导入保存失败，补充 `FILE_ACCESS_PERSIST` 权限并保留选择器原始 URI，持久化失败时降级为本次会话可用，协议版本升至 `2026-12-29.7`**；**0.7.3：应用主题增至 14 套并全部展示、修复深浅色切换与预览、修复点击翻页无卷页动画与左侧阴影残留、修复文件夹读取及无 FolderSelection 能力设备的手动导入回退，协议版本升至 `2026-12-29.8`** |
| 目标平台 | HarmonyOS / API 26（`targetSdkVersion: 26.0.0`），向下兼容 `6.0.1(21)`，`runtimeOS: HarmonyOS`，设备类型 `phone` / `tablet` / `2in1`，`supportWindowMode: ["fullscreen","split","floating"]` |
| 交付物 | `/workspace/DuskGlowReader-unsigned.hap`（未签名）、`/workspace/DuskGlowReader-source.zip`（源码包）、`/workspace/DuskGlowReader/`（源码目录） |

## 2. 构建环境与可复现命令

命令行工具链位于沙箱 `/opt/harmonyos/command-line-tools`（HarmonyOS SDK 26.0.1.450，含 `hvigorw`、`ohpm`、API 26 SDK）。

```bash
export DEVECO_SDK_HOME=/opt/harmonyos/command-line-tools/sdk
export PATH=/opt/harmonyos/command-line-tools/bin:/opt/harmonyos/command-line-tools/tool/node/bin:$PATH
cd /workspace/DuskGlowReader

# debug 未签名 HAP：entry/build/default/outputs/default/entry-default-unsigned.hap
hvigorw assembleHap --no-daemon

# release 混淆 HAP
hvigorw assembleHap --no-daemon -p buildMode=release

# 全量校验（必须全绿后再交付）
node scripts/check-oss-hygiene.cjs
node scripts/check-architecture.cjs
node scripts/release-contracts.cjs
node scripts/release-contracts.cjs --verify-cache
node --test tests/*.test.cjs
```

**签名说明**：`build-profile.json5` 中 `signingConfigs: []` 必须保持为空；未签名 HAP 由用户自行签名安装。若需本地调试签名，可将 `signingConfigs` JSON 放在仓库外部（默认 `~/.ohos/config/duskglow-debug-signing.json`，或环境变量 `DUSKGLOW_HARMONY_SIGNING_FILE`），`hvigorfile.ts` 会自动注入。

## 3. 主题体系（改 UI 时的关键入口）

### 3.1 14 套可自由切换的应用主题

| ID | 名称 | 深色基调 | 浅色基调 |
|---|---|---|---|
| `duskGlow` | 暮色电光（默认） | `#0A0B1B` + 紫粉霓虹 | `#F6F4FF` |
| `auroraMint` | 极光青柠 | `#06171A` + 薄荷荧光 | `#F0FDFA` |
| `sakuraNeon` | 霓虹樱粉 | `#180C20` + 樱粉光晕 | `#FFF5FA` |
| `amberInk` | 琥珀墨金 | `#15110D` + 暖金 | `#FFFBF3` |
| `forestMoss` | 森苔晨雾 | `#0C1510` + 苔绿晨光 | `#F4F7EF` |
| `berryCream` | 莓果奶霜 | `#1A0E14` + 莓红奶霜 | `#FFF4F7` |
| `seaGlass` | 海盐琉璃 | `#081820` + 海盐珠光 | `#F0FAFC` |
| `mochaLatte` | 黑巧拿铁 | `#14100C` + 咖啡奶泡 | `#FAF5EF` |
| `wisteriaMist` | 紫藤雾霭 | `#141020` + 薰衣草雾 | `#F8F5FF` |

- 定义：`entry/src/main/ets/core/theme/AppThemes.ets`（`AppThemeColors`、`AppTheme.all`、`AppTheme.resolve`）。
- 响应式注入：`core/theme/Palette.ets` 的 `@ObservedV2 PaletteTokens` + `applyAppPalette(id, dark)`；所有外壳页面读 `Palette.*` 自动刷新。
- 持久化：`core/theme/AppearanceStore.ets` 的 `appThemeId` / `appThemeRevision` / `setAppTheme()`，键 `app_theme`。
- 选择 UI：`core/widgets/theme/PaperThemePicker.ets`（5 个纸墨预设卡 + 跟随阅读开关 + 底色/强调色/文字色 44vp 色块，实时预览、应用自定义、恢复纸墨金）→ `features/settings/AppearancePage.ets`「应用主题」区块与 `features/reader/settings/PaperThemePanel.ets`（阅读设置「背景」页签）共用；主题由 `core/theme/PaperThemeStore.ets` 持久化并经 `applyPaperPalette` 驱动全应用 `Palette`；旧 14 套 `AppThemes` 仅作兼容映射，`AppThemePicker` 已删除。新手清单也有「挑选界面主题」步骤。
- 关键文字与强调色深浅两态均满足 WCAG AA；`tests/app-themes.test.cjs` 守护。
- **解耦原则**：应用主题控制外壳；正文护眼配色由 `core/theme/ReaderThemes.ets`（18 套预设 + 最多 24 套自定义）独立控制，切换应用主题不改正文配色。
- **对比度修复（2026-12-29）**：应用主题 `duskGlow` 深色 `textTertiary` 调至 `#9A94C2`、`sakuraNeon` 浅色调至 `#785468`；阅读主题 `duskGlow` 的 `onAccent` 改为深色 `#1B0B2E`（原白字在 `#C084FC` 上仅 2.64:1），`mist/green/rose/parchment/twilightPaper` 的 `secondaryText` 加深，控制栏与按钮填充底色对比度全部 ≥ 4.5:1。审计脚本规则：正文/次要文字 ≥ 4.5，强调色 ≥ 3.0。

### 3.2 视觉令牌与共享组件

- 品牌色资源：`entry/src/main/resources/base/element/ui_colors.json`、`dark/element/ui_colors.json`、`base/element/color.json`；浅色三级文字 `app_text_tertiary` 已调至 `#6B6590` 满足 AA。
- 圆角与动效：`core/theme/Metrics.ets`（`Radius.cover=16`、`card=24`、`panel=28`、`sheet=32`、`pill=999`；`Motion.response=0.30`、`damping=0.76`）。
- 共享组件：`core/widgets/glass/GlowBackdrop.ets` 导出 `GlowBackdrop` 与 `NeonProgressRail`；**`@Param` 不可命名为 `height`**（与 ArkUI 内置属性冲突，API 26.0.1 编译失败），已用 `washHeight` / `railHeight`。
- 玻璃材质：`core/theme/GlassKit.ets` 三级降级（API 26+ `ImmersiveMaterial` → `BlurStyle` → 实底），统一由 `GlassModifiers.ets` / `NativeUI.ets` 包装。阅读器浮层（顶栏胶囊、底部工具栏、进度条、朗读面板、阅读设置面板）使用 `ReaderPalette.glassTint()` 与应用玻璃偏好联动，阅读主题独立配色不被应用主题染色。
- 书籍加载（0.4.0）：`core/library/TextCache.ets` 新增版本化解析缓存（`<id>.dgc` 与 EPUB `assets/document.dgc` + `.meta`）；`ReadingWorker.cacheTextFile`、`EpubStore.openEpub` 在 worker 中解析并写缓存，只返回小元数据，修复大书（>16 MB）taskpool 结果序列化异常；`LibraryStore.readBook` 增加同进程内存热缓存，再次打开同书直接复用；旧缓存通过文件头 `DKC1` 自动失效重建。
- 界面重排（0.4.0）：默认应用主题 `amberInk` 改为暖纸底 + 暖金强调（`#F7F3EA` / `#96652A`），默认浅色，`ui_refresh_v1` 一次性迁移旧默认 `duskGlow`；`Type` 收敛为 26/22/20/17/15/13/12/11 并将 15.5/13.5/12.5 等硬编码统一为令牌；`TabPageHeader` 改为思源宋体标题 + 单色强调条；阅读设置拆分为 `features/reader/settings/` 下 5 个面板组件，面板容器改为自绘标题 + 胶囊页签。
- 偏好迁移（0.3.0）：`LibraryStore.initialize()` 读取 `reader_layout_version`，旧版（< 2）通过 `ReaderLayout.restore(raw, true)` 把平铺默认一次性迁移为书籍化默认（缩进 2、两端对齐、行距 1.8、段距 12，旧默认 20fp 字号迁到 18fp），随后写入版本号；`ReaderLayout.restore` 不带升级参数时保持原样，用户后续主动选择「不缩进」不会被重复覆盖。
- 阅读设置面板（0.3.0）：`bindSheet` 宿主在液态玻璃开启时使用透明背景，`ReaderSettingsSheet` 自绘标题行（当前主题名 + 关闭）与四枚页签（选中下划线），根容器 28vp 模糊 + 圆角裁剪，暴露真实毛玻璃。
- 字体与字号：`core/fonts/FontCatalog.ets` 内置 `wenkai`（霞鹜文楷 Lite）、`noto_serif_sc`（思源宋体，rawfile `fonts/`）；`FontStore.initialize()` 首次启动复制到私有目录、`attachUI()` 用 `file://` 注册，`tests/appearance-fonts.test.cjs` 守护。`Type` 梯度为 display 26 / title 22 / pageTitle 20 / headline 17 / body 15 / label 13 / caption 12 / tab 11。全局界面字号 `uiFontScale` 通过 `Palette.ets` 的 `applyUiFontScale()` 调平台 `setFontSizeScale`，`AppScope/resources/base/profile/configuration.json` 声明 `fontSizeMaxScale: 1.3`；阅读正文显式 `minFontScale/maxFontScale(1)` 保持分页测量一致。入口在「外观与主题 → 界面字号」与「应用字体」页。
- 应用图标：`AppScope/resources/base/media/` 下 `app_icon.png`、`background.png`、`foreground.png`、`layered_image.json`（深靛紫粉渐变 + 发光书本闪电）。
- 应用形象与背景（0.5.0）：`core/theme/ThemeStudioStore.ets` 管理 `theme_studio_v1` 偏好（`backgroundImage` / `backgroundOpacity` / `appName` / `appIcon`），图片经 `core/theme/ImageAssets.ets` 压缩后写入 `filesDir/theme/`；`ThemeBackdrop` 在首页 / 书库 / 我的 / 所有 `AppPage` 二级页作为底层铺满；`AppIdentityIcon` + `studio.displayName` 用于我的、关于、协议页、隐私锁与欢迎信；`features/settings/PersonalizationPage.ets` 提供选图、透明度滑块与重置。
- 按钮主题适配（0.5.0）：`AppThemeColors` 新增 `onAccent` / `danger` / `dangerSoft`，`Palette` 同步响应式令牌；全仓移除 `ButtonStyleMode.EMPHASIZED`（系统蓝），主按钮统一 `NORMAL + Palette.accent + Palette.onAccent`，次按钮 `surfaceAlt + textPrimary`，危险操作 `dangerSoft + danger`；`Palette.warning` 不再用作文字色；开关 / 滑块 / 复选框统一 `selectedColor(Palette.accent)`。
- 阅读设置与阅读背景（0.6.0）：`features/reader/settings/*` 五页统一为圆角卡片 + 章节标记 + `ReaderLayoutControl`（± 44vp 步进、`SliderInteraction.SLIDE_ONLY`）；`ReaderSettingsSheet` 使用 46vp 胶囊页签与 `NativeUI.readerSheetOptions`（68% / 86% 高度）。`ThemeStudioStore` 新增 `readerBackgroundImage` / `readerBackgroundOpacity`（默认 0.68，10%–100%），`ReaderBackdrop` 铺于 `ReaderPage` 底层，翻页表面与叶子通过 `transparentBackground` / `transparent` 透出；`ReaderBackgroundPanel` 提供选图、移除与透明度滑块。
- 液态玻璃透明度（0.6.0 引入，0.7.0 扩大到 10%–95%）：`AppearancePage → 视觉材质` 提供不透明度滑块（`previewGlassOpacity` 拖动预览、`setGlassOpacity` 落盘）；阅读设置背景页同步快捷调节；`ReaderPalette.glassTint` 下限降至 0.40，`GlassKit.surfaceTint` 让回退模糊层读取用户透明度。
- 桌面图标（0.6.1）：默认桌面图标为海盗猫自拍分层图标（`AppScope/resources/base/media/{background,foreground,app_icon}.png`，模糊背景 + 704px 圆角前景），直接随包生效；`scripts/apply-brand.py` 可重新生成分层图标并改写 `app_name` / `EntryAbility_label`；应用内「应用形象」明确说明系统限制并提供脚本命令。
## 4. 代码结构与功能地图

| 领域 | 关键路径 |
|---|---|
| 导航壳与路由 | `pages/shell/`（`AppShell`、`ShellTabs` 3 页签、`routes/`）、`core/router/AppRouter.ets` |
| 首页 / 书架 / 我的 | `features/home/`、`shelf/`、`mine/`，卡片在 `home/cards/`、`shelf/parts/` |
| 阅读器 | `features/reader/`：`ReaderPage.ets`、`ReaderChromeParts.ets`、`ReaderAutoReadControl.ets`、`ReaderImageViewer.ets`、`ReaderPagedSurface.ets`、`ReaderCurl.ets`、`ReaderLeafView.ets`、`ReaderScrollContent.ets`、`ReaderPageMotion.ets`、`ReaderSettingsSheet.ets`、`ReaderPresets.ets`、`ReaderImageResolver.ets`、`ReaderImageMetrics.ets`、`ReaderViewModel.ets`、`ReaderSession.ets` |
| 解析与排版核心 | `core/library/`（EpubZip / EpubXml / EpubDocument / EpubStore / LibraryStore / ReaderMode / ReadingWorker）、`core/reading/`、`core/fonts/` |
| 隐私与备份 | `core/privacy/PrivacyLockStore.ets`、`features/privacy/PrivacyLockOverlay.ets`、`features/settings/PrivacyLockPage.ets`、`core/backup/BackupCipher.ets`、`LibraryBackup.ets`、`DataPage.ets` |
| 帮助、法律与欢迎过渡 | `features/help/`、`legal/`、`core/help/`；协议正文唯一来源 `entry/src/main/resources/rawfile/legal/documents.json`（`2026-12-29.8`，6 份文档：`terms` + `disclaimer` + `privacy` + `privacyChoices` + `third-party-services` + `licenses`，需同意 `terms` + `privacy`） |

**已实现**：TXT / EPUB 2/3 / PDF 导入与书籍化排版（首行缩进 2 字符、两端对齐、1.8 倍行距、标题按字号行高、图片按真实宽高比）、开书懒解压与首屏优先、书架分组 / 排序 / 置顶 / 搜索 / 批量管理 / 文件夹扫描、全应用统一纸墨界面主题（5 预设 + 自定义三色 + 跟随阅读主题）、18 套阅读主题 + 自定义主题（对比度全达标）、内置霞鹜文楷 / 思源宋体 + 系统字体 + 本机 TTF/OTF 字体导入、全局界面字号四档调节、滚动 / 水平 / 覆盖 / **仿真翻页**、**按真实分页推进的自动阅读**（手动翻页暂停）、**EPUB 插图全屏放大**、目录与进度记忆、书签、划线与想法笔记、正文搜索、离线朗读（段落级）、阅读统计与 24h 热力图、**隐私书架 PIN 锁**、**AES-256-GCM 加密备份**、缓存清理、手机 / 平板 / `2in1` 适配。

**已删除（不得恢复）**：书源（ORSP / Legado）、发现页、全局搜索、在线阅读、换源、书源管理、WebDAV、下载任务、在线字体下载、`ohos.permission.INTERNET`、HTTP 客户端与 `request.downloadFile`。

**尚未覆盖 / 已知边界**：MOBI / AZW3 / CBZ 漫画解析、Komga、AI 伴读、听书句级高亮、EPUB 横屏双页、完整 i18n 与全量硬编码令牌化；2in1 / 分屏 / 悬浮窗仅完成配置，未做真机回归；未签名 HAP 需用户自行签名。内置字体会使未签名 HAP 体积增加约 36 MB。

## 5. 踩坑记录与护栏

1. **API 26.0.1 编译冲突**：上游 `FolderSheet.ets` 的私有方法 `create` 与组件内置属性冲突，改名 `createFolder`；自定义 `@Param` 禁用 `height` 等 ArkUI 内置属性名。
2. **module.json5 schema**：`supportWindowMode` 属于 ability 级字段，不能写在 module 级 `windowMode`。
3. **架构护栏**：`scripts/check-architecture.cjs` 校验依赖方向、函数 ≤ 50 行、文件预算（默认 400 行），并**禁止全仓 HTTP / 下载入口**；基线只允许缩小，当前 2 项豁免：`AppearanceStore.ets` 518 行、`ReaderPage.ets` 401 行（已从 569 行拆出 `ReaderChromeParts.ets`，继续向 400 行收缩）。新增大段代码优先拆组件 / 工具文件。
4. **空 catch**：全仓 0 处空 catch，异常均记录 `[DuskGlow] ignored local failure` 或给出用户提示。
5. **发布契约**：`release-contracts.cjs` 当前校验 389 个稳定字段；新增持久化字段后运行 `--write` 更新 `entry/serialization-obfuscation-rules.txt`，release 构建后运行 `--verify-cache`。
6. **品牌与文案同步**：改应用名或离线口径时，同步 `AppInfo.ets`、`AppScope/app.json5`、法律文档、`README.md`、`ARCHITECTURE.md`、`CORE_FEATURES.md`、`DESIGN.md`、`SECURITY.md`、`CONTRIBUTING.md`、`CLA.md`、`docs/DOCUMENTATION.md`、`.github/` 模板与相关测试；保留上游致谢与 `LICENSE`。
7. **单机化验证**：`tests/offline-features.test.cjs` 与 `tests/app-themes.test.cjs`、`tests/legal-consent.test.cjs` 是防止旧能力回潮的关键回归。

## 6. 最终验证基线

- `hvigorw assembleHap --no-daemon`：**BUILD SUCCESSFUL**
- `hvigorw assembleHap --no-daemon -p buildMode=release`：**BUILD SUCCESSFUL**
- `node scripts/check-oss-hygiene.cjs`：315 文件、0 违规
- `node scripts/check-architecture.cjs`：156 ETS 文件、60 个源函数（最大 29 行）、111 文件受预算约束（2 项基线）
- `node scripts/release-contracts.cjs` 与 `--verify-cache`：389 个稳定字段校验通过
- `node scripts/check-brand-hygiene.cjs`：0 违规，免责声明存在
- `node --test tests/*.test.cjs`：**201 tests / 201 pass / 0 fail**

## 7. 后续功能修改建议流程

1. 先读本文档与 `ARCHITECTURE.md`、`DESIGN.md`；确认改动属于视觉令牌、功能逻辑还是品牌 / 法律文案。
2. 改视觉：优先调整 `AppThemes.ets` / `Palette.ets` / `ui_colors.json` / `Metrics.ets`，避免逐页硬编码；不要改变阅读页正文护眼配色边界。
3. 增功能：新模块放 `features/<模块>/` 或 `core/<域>/`；大页面拆 `@ComponentV2` 子组件以满足行数护栏；`@Param` 命名避开 ArkUI 内置属性；**严禁新增网络入口**。
4. 改品牌 / 文案：同步资源、法律文档与对应测试断言；不要重新引入书源 / WebDAV / 云同步措辞。
5. 改动后按第 2 节跑全部校验 + debug / release 编译，再复制新 HAP 到 `/workspace/DuskGlowReader-unsigned.hap` 并重新打包 `DuskGlowReader-source.zip`。

## 0.7.0 变更摘要

- 新增 2 套应用主题（远山青蓝、竹青纸墨）与 6 套阅读主题（青瓷、旧书墨、月白、石墨、墨蓝、咖啡夜）。
- 应用显示名改为「阅读」；首次安装改为「欢迎使用」过渡动画，移除致读者的一封信及其页面/入口。
- 阅读设置面板全面改用应用主题与外层卡片语言，面板高度自适应，消除底部空白。
- 仿真翻页改为真卷页（`ReaderCurlCanvas` + 离屏快照），继承松手速度并保留回退路径。
- 液态玻璃不透明度扩大到 10%–95%，联动模糊/饱和/亮度/高光。
- 新增 `ReaderInsets` 统一边距模型，固定状态栏槽位、安全区变化重新分页、下边距半行步进。

## 0.7.1 变更摘要

- 应用主题再增 3 套（暮紫星河、珊瑚暖砂、靛青瓷），共 9 套，深浅色板对比度全部达标。
- 修复仿真翻页：屏内相邻页不再与当前页文字叠加（自定义背景图下尤其明显）；新增 `ReaderCurlSnapshot` 屏幕外离屏快照层与 `ReaderCurlSnapshotter` 批次抓取，翻页完成后复位卷页状态，文字正常显示；回弹、跨章与快照失败路径均有回退。
- 进入书籍默认纯净阅读（`chromeVisible = false`，`onShown` 复位设置/目录/工具弹层），PDF 阅读页一致。
- 下边距继续修正：状态栏槽位增加 14vp 呼吸、状态栏底部独立间距、`pageBottomSafety` 8vp、`minBottom` 16vp；背景图蒙层随图片不透明度增强，避免文字与背景混杂。
- 208 项单测、303 字段契约、架构/开源/品牌检查通过。

## 0.7.2 变更摘要

- 修复「从文件夹导入」保存失败：`module.json5` 声明 `ohos.permission.FILE_ACCESS_PERSIST`（`persistPermission` 的必需权限），此前缺失导致持久化授权直接抛出 201 并显示“文件夹权限保存失败”。
- 文件夹授权、激活、撤销与记录均保留系统选择器返回的原始 URI（含尾斜杠），比较与显示通过 `sameFolder` / `displayName` 兼容旧记录，避免权限与 URI 不匹配。
- 持久化失败不再阻断导入：降级为本次会话临时授权，仍可扫描并导入书籍，同时提示重启后需重新选择；临时记录不写入偏好存储。
- 新增文件夹授权与权限声明回归测试，209 项单测、304 字段契约、架构/开源/品牌检查通过。

## 0.7.3 变更摘要

- 应用主题增至 14 套：新增森苔晨雾、莓果奶霜、海盐琉璃、黑巧拿铁、紫藤雾霭，深浅色板均通过 WCAG AA 对比度校验。
- 修复主题选择器只渲染前 4 套的问题：改为两列卡片遍历全部主题；预览色条跟随当前浅色/深色变体；`refreshAppPalette()` 直接按模式计算明暗，避免切换深浅色时沿用旧色板；`Palette.glowDeep` 纳入响应式令牌。
- 修复仿真翻页点击无卷页动画：新增 `ReaderCurlRunner` 逐帧驱动 `curlProgress`（`animateTo` 不驱动 Canvas 重绘）；翻页结束先同步切换目标页并退出卷页态，再异步统计页数，消除左侧阴影残留约 1 秒的问题。
- 修复文件夹读取：列举目录时使用去尾斜杠 URI，并依次回退 `FileUri.path` 与已打开文件句柄的路径；系统不支持 `FolderSelection` 时隐藏文件夹按钮并引导一次多选文件导入（`maxSelectNumber: 500`）。
- 212 项单测、304 字段契约、架构/开源/品牌检查通过。
