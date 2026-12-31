# harmony-reader UI 设计指南

本文件定义阅读（基于元知 Origo X 二次开发，ArkTS / Stage 模型，minSdk API 21，target API 26）的全应用统一纸墨主题（5 套预设 + 自定义三色 + 跟随阅读主题）、响应式色板、玻璃材质边界与共享组件索引，同时坚持 HarmonyOS 原生交互与系统组件优先。

## 全应用统一纸墨主题（5 套预设 + 自定义 + 跟随阅读主题）

界面主题由 `core/theme/PaperInk.ets` 定义令牌与预设、`core/theme/PaperThemeStore.ets` 持久化并联动 `core/theme/Palette.ets` 投射到全应用，入口在「我的 → 外观与主题 → 应用主题」与「阅读设置 → 背景 → 界面主题」（共用 `core/widgets/theme/PaperThemePicker.ets`）。切换立即生效，无需重启；`AppearanceStore.appDark` 为深色或跟随系统暗色时自动改用深色纸面变体。

| 预设 | 浅色纸面 / 卡片 / 强调色 | 深色纸面 / 卡片 / 强调色 | 气质 |
| --- | --- | --- | --- |
| 纸墨金 `paper`（默认） | `#F5F2E9` / `#FFFDF8` / `#A98C50` | `paperDarkVariant`：纸面与金混合压暗、暖金提亮 | 暖米纸面 + 橄榄金 + 墨色文字 |
| 素白 `snow` | `#F7F8F8` / `#FFFFFF` / `#5F7F7B` | 同上自动派生 | 极简冷白与青灰金 |
| 青瓷 `celadon` | `#EDF3EE` / `#FBFEFA` / `#4C7C62` | 同上自动派生 | 清雅青瓷与竹影 |
| 胭脂 `rose` | `#F8F0EC` / `#FFFBF8` / `#B4756B` | 同上自动派生 | 柔和暖粉与胭脂红 |
| 夜墨 `night` | `#22242A` / `#2F333B` / `#C8A96A` | 已是暗色，原样使用 | 夜间深墨 + 暖金 |

- 每套主题包含纸面 `paper`、面板 `sheet`、卡片 `card` / `cardAlt`、轨道 `track`、强调 `gold` / `goldDeep` / `goldSoft` / `goldFill`、墨色 `ink` / `inkSoft` / `inkFaint`、分隔 `hairline` 与 `white` / `dock`；`applyPaperPalette` 映射为 `Palette.bg` / `surface` / `surfaceAlt` / `accent` / `accentSoft` / `onAccent` / `danger` / `dangerSoft` / 三级文字 / 描边 / `tint*` / 热力图色阶与玻璃光晕令牌；`onAccent` 由 `paperReadableOn` 按对比度计算，所有按钮、开关、滑块、复选框统一使用主题令牌，禁止系统默认蓝色强调。
- **自定义配色**：主题选择器提供界面底色、强调色、文字色三组 44vp 色块，选色即实时预览整个界面；「应用自定义」写入 `reader_chrome_theme_v1`，可「恢复纸墨金」；暗底自定义会派生暗色纸面与提亮表面，保证二级文字在卡片上 ≥ 4.5:1。
- **跟随阅读主题**：开关打开时界面主题取阅读主题的纸面、金色与墨色，并随阅读主题切换自动刷新；关闭后使用固定预设或自定义配色。
- **旧主题兼容**：`core/theme/AppThemes.ets` 保留历史 14 套应用主题色板与 `applyAppPalette(id, dark)` 作为兼容层，旧 ID 自动映射到最接近的纸墨预设（如 `amberInk` → `paper`、`verdantInk` → `celadon`、`coralPaper` → `rose`、`night` → `night`）。`AppThemePicker` 已移除，不再有两套选择器。
- **自定义背景与透明度**：`ThemeStudioStore` 保存用户图片（压缩到 2048px JPEG → `filesDir/theme/`）与 `backgroundOpacity`（0.10–1.00）；`ThemeBackdrop` 铺满所有根 Tab 与 `AppPage` 页面，上层覆盖 18% 主题底色保证文字对比；无背景时回退 `GlowBackdrop` 柔光。入口「我的 → 应用形象 / 外观与主题 → 应用形象」。
- **自定义名称与图标**：`AppIdentityIcon` 与 `ThemeStudioStore.displayName` 用车用户设置替换默认应用名与图标（关于页、我的页、协议门禁、隐私锁、欢迎过渡与导出文件名）；桌面启动器名称/图标由系统管理，页面内已明确说明。
- 阅读设置（0.6.0+）：六页统一采用 3vp 强调色章节标记、20vp 圆角卡片、`ReaderLayoutControl`（值胶囊 + 44vp 减/加按钮 + 仅拖动滑块）；面板高度 68%（平板 86%），页签高 46vp、选中态用 `accentTint(0.18)` 药丸，字号/颜色跟随阅读主题，与应用纸墨 UI 同源。
- 阅读背景与玻璃透明度（0.6.0）：`ReaderBackdrop` 位于正文下层（主题底色 + 图片按 `readerBackgroundOpacity` 叠加 + 16% 主题色罩层），翻页表面透明化；`玻璃不透明度` 滑块同时出现于外观页与阅读背景页，`glassTint` 最低 0.10。
- 桌面图标（0.7.0 沿用 0.6.1 资产）：默认桌面图标为海盗猫自拍分层图标（模糊背景 + 704px 圆角前景）；系统禁止运行时替换桌面图标，`scripts/apply-brand.py` 负责构建期重写。
- 「我的」页（0.5.0+）：顶部品牌卡（自定义图标、名称、版本与个人自用标识）+ 藏书/笔记/界面主题三项统计 + 2×2 快捷入口（外观与主题、笔记、应用形象、数据与备份）+ 三组列表（偏好与内容、数据与隐私、关于），全部卡片使用 `Palette.surface` 与主题描边；窄屏单列，宽屏（≥ 840vp 且 `ResponsiveLayout.isWideLayout`）左侧品牌与快捷入口、右侧三组列表的双栏布局。
- **界面主题与阅读主题分工**：界面主题控制整个应用外壳与阅读工具栏（书库、首页、我的、设置与二级页全部读取响应式 `Palette.*`）；正文阅读页仍使用 `ReaderThemes.ets` 与 `ReaderTokens`（18 套护眼预设 + 自定义主题），开启「跟随阅读主题」时外壳随正文主题联动。

## 纸墨视觉语言（全应用统一）

- **去霓虹、去投影**：全工程不再使用 `.shadow()` / `ShadowStyle`；非阅读页不使用 `linearGradient` 霓虹渐变。`GlowBackdrop` 改为纸面色纵向渐变 + 右上 260vp 柔光圆（`Palette.glowIndigo` + blur 72），`NeonProgressRail` 令牌改为金色系；`GlassPill` 选中态为 `Palette.accent` 实色 + `onAccent` 文字；「继续阅读」按钮为实色强调胶囊。
- **尺度**：封面 16vp、卡片 20vp（`Radius.card`）、面板 28vp、半模态 32vp；卡片边框 0.5vp `Palette.cardBorder`，以 hairline 与纸面色阶分层；`SectionHeader` / `TabPageHeader` 标题加 0.4–0.5 字距。
- **触摸与无障碍**：小图标按钮、色块、筛选芯片、星级等触摸区 ≥ 44vp（`Size.minimumTouch`），图标按钮补 `accessibilityText` / `accessibilityGroup`。
- **阅读护眼边界**：`ReaderThemes` 18 套护眼阅读主题保持不变，默认仍为护眼阅读配色；界面主题不覆盖正文配色，只提供「跟随阅读主题」联动。


## 设计原则

1. **内容实底，浮层玻璃**：书封、正文、内容列表与设置项主体保持实底（`Palette.surface` / `Palette.bg`）；仅浮在内容之上的 chrome（TabBar、滚动后顶栏、多选或主操作底条、阅读器上下浮层、半模态与悬浮按钮）使用材质。
2. **三级材质降级（统一由 `GlassKit` 解析）**：
   - **API 26+ 且支持沉浸材质**：`uiMaterial.ImmersiveMaterial`（系统光感材质）。
   - **API 21–25 或不支持沉浸材质**：`BlurStyle` 系统模糊 + 中性兜底色。
   - **关闭玻璃或降级兜底**：`BlurStyle.NONE` + 实底 `Palette.surface`。
   - 玻璃档位保持 `thin` / `regular` / `thick` 与开关偏好，页面禁止直接手写模糊参数或各自判定 API 版本。
   - 阅读器浮层因正文配色独立于应用主题，统一使用 `ReaderPalette.glassTint()` 生成与阅读主题联动的半透明底色（最低不透明度 0.70，默认玻璃不透明度 0.72 可透出模糊正文），关闭玻璃时退化为实底 controlBar / surface；设置面板使用 `surface` 变体。
   - 阅读设置半模态宿主在开启液态玻璃时使用透明 `backgroundColor`，由面板根容器承担 28vp 模糊与圆角裁剪，标题行与页签改为自绘（跟随阅读主题文字色，含关闭按钮），确保浅深阅读主题下毛玻璃与可读性同时成立。
3. **一种交互只有一套共享入口**：
   - 二级页面统一使用 `AppPage`（`NavDestination` + 浮动模糊标题栏 + 自动安全区与内容限宽）。
   - 一级根 Tab 页统一使用 `TabPageHeader`（大标题 + 右侧操作槽位），底部 3 个页签（首页、书库、我的）。
   - 确认对话框统一使用 `AppConfirm`；提示统一使用 `AppFeedback`；异步加载 / 空 / 失败统一使用 `AsyncStateView` / `EmptyStateCard`；半模态统一使用 `NativeUI.sheetOptions` / `compactSheetOptions`。
4. **现代与克制布局**：`16/24vp` 栅格留白，`20vp` 卡片圆角，`28vp` 半模态圆角；宽屏（宽度 ≥ `600vp` 且横屏）切换左侧竖向导航并保持内容区限宽居中。严禁添加无实际信息价值的装饰性英文标签或假状态指示。
5. **模块预算与稳定边界**：`pages`、`features`、`core/theme`、`core/widgets` 纳入 `scripts/check-architecture.cjs` 行数预算（默认 400 行，2 项基线豁免且只允许缩小）；新页面与新组件应保持单文件 ≤ 300 行。所有持久化键名与用户数据保持向后兼容，不随意升级 `compatibleSdkVersion`。

## 字体与字号体系

- **界面字号梯度**（`core/theme/Metrics.ets` 的 `Type`，fp）：`display 26 / title 22 / pageTitle 20 / headline 17 / body 15 / label 13 / caption 12 / tab 11`，紧凑统一的 1.15–1.25 节奏，15 号正文、12 号次要信息，组件内不再散落 15.5 / 13.5 / 12.5 等自定义字号（已统一收敛到令牌）。
- **全局界面字号**：`AppearanceStore.uiFontScale`（0.85–1.25，预设 0.9 / 1 / 1.12 / 1.25）通过 `Palette.ets` 的 `applyUiFontScale()` 调用平台 `setFontSizeScale`，所有 fp 文本整体缩放；`AppScope/resources/base/profile/configuration.json` 声明 `followSystem` 与 `fontSizeMaxScale: 1.3` 兜底。入口在「外观与主题 → 界面字号」与「应用字体」页。
- **阅读正文独立**：正文分页测量基于 vp，阅读页文本显式 `minFontScale(1).maxFontScale(1)`，只受阅读设置内「文字大小」（14–32，默认 18）与行距控制，不受界面字号影响。升级时 `reader_layout_version` < 2 的旧偏好会被一次性迁移为书籍化默认（缩进 2、两端对齐、行距 1.8、段距 12、默认字号 18），避免沿用旧版平铺样式。
- **字体来源**：`FontCatalog` 内置 `system`、`harmony_os_sans`、`wenkai`（霞鹜文楷 Lite）、`noto_serif_sc`（思源宋体）；首次启动将 rawfile 字体复制到应用私有目录后以 `file://` 注册，后续可离线使用；本机 TTF / OTF 导入保持原有校验与去重逻辑。
- **默认纸墨风格**：应用默认主题改为 `amberInk`（暖纸底 `#F7F3EA`、白卡片、暖金强调 `#96652A`），首次启动默认浅色模式；旧安装未显式选主题时通过 `ui_refresh_v1` 一次性迁移到纸墨主题。根页签标题使用内置思源宋体（`DuskGlowNotoSerifSC`）与单色强调竖条，去除霓虹渐变装饰。
- **阅读设置面板**：与应用外壳同色（`Palette.*` + `ReaderSettingsCard`），内容自适应高度（`FIT_CONTENT`）；五段胶囊页签「背景 / 文字 / 段落 / 页面 / 翻页」；背景页为横向主题缩略卡与自定义入口，文字页含字体 chips、字号步进与滑块、字重与实时预览卡，段落页为行距/段距/字间距/首行缩进/两端对齐，页面页为一键排版、页边距与状态栏，翻页页为 2×2 翻页方式卡与进度滑块。
- **对比度**：应用 14 套主题深浅色板的三级文字与强调色全部满足 WCAG AA；18 套阅读主题的正文字、次要文字在背景、控制栏、按钮底色上均 ≥ 4.5:1，`duskGlow` 阅读主题强调钮改用深色 `onAccent`。

## 共享组件索引

| 范围 | 入口文件 | 说明 |
| --- | --- | --- |
| 界面主题与响应式色板 | `core/theme/{PaperInk,PaperThemeStore,Palette,AppThemes,AppearanceStore}.ets` | 纸墨 5 预设、自定义三色、跟随阅读主题、深色变体、统一投射与旧 ID 兼容 |
| 应用形象与自定义背景 | `core/theme/{ThemeStudioStore,ImageAssets}.ets`、`core/widgets/{AppIdentityIcon,glass/ThemeBackdrop}.ets`、`features/settings/PersonalizationPage.ets` | 名称、图标、背景图、透明度与持久化 |
| 界面主题选择器 | `core/widgets/theme/PaperThemePicker.ets` | 5 个预设卡 + 跟随阅读开关 + 底色/强调色/文字色 44vp 色块、实时预览、应用自定义与恢复纸墨金（外观页与阅读设置共用） |
| 阅读主题与令牌 | `core/theme/{ReaderThemes,ReaderTokens,ReaderCustomTheme,Metrics,Tokens}.ets` | 18 套护眼阅读主题、自定义配色、尺寸常量 |
| 玻璃材质与修饰器 | `core/theme/{GlassPolicy,GlassKit,GlassModifiers,NativeUI}.ets` | 三级降级、档位解析、Tab/Header/Bar/Panel 修饰器 |
| 响应式断点 | `core/theme/ResponsiveLayout.ets` | `inset`、`shelfColumns`、`isWideLayout`、`sheetHeight` |
| 页面骨架 | `core/widgets/page/{AppPage,TabPageHeader}.ets` | 二级页统一标题栏与安全区；一级页大标题头 |
| 玻璃容器 | `core/widgets/glass/{GlassBar,GlassIconButton,GlassPill,GlowBackdrop}.ets` | 底部操作条、圆形图标按钮、筛选胶囊、纸墨柔光与金色进度条 |
| 反馈与状态 | `core/widgets/feedback/{AppFeedback,AppConfirm,AsyncStateView}.ets` | Toast/SnackBar、确认弹窗、状态视图 |
| 分组列表与分段 | `core/widgets/list/{SettingsGroup,SettingsRow,SettingsToggleRow,SectionHeader,SegmentedControl}.ets` | 卡片分组设置项与分段选择器 |
| 书籍封面 | `core/widgets/book/{BookCover,DefaultCoverStyle}.ets` | 实底封面与默认封面配色 |

## 开发约束

- 新组件一律 `@ComponentV2` + `@Local` / `@Param`；跨组件可观察模型用 `@ObservedV2` + `@Trace`。`@Param` 命名不得与 ArkUI 内置属性冲突（如 `height`，已用 `washHeight` / `railHeight`）。
- `padding/margin` 使用 `{ left/right/top/bottom }`，ArkTS 不认 `horizontal/vertical`。
- 主题色与文字对比度变更必须通过 `node --test tests/app-themes.test.cjs` 与 `node --test tests/unified-theme.test.cjs`（5 预设 × 明暗 + 自定义三色对比度、无阴影/霓虹、单一选择器）。
