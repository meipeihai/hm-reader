# 核心功能维护

本说明是 harmony-reader（离线优先鸿蒙版）当前核心流程的维护入口。正文、控件、路由与弹层均使用 ArkTS / ArkUI；不依赖任何在线服务或书源协议，唯一网络能力是默认关闭、用户显式开启的可选 WebDAV 云同步（`core/sync`）。

## 视觉与交互

### 全应用统一纸墨主题（5 套预设 + 自定义配色 + 跟随阅读主题）

- `core/theme/PaperInk.ets` 定义纸墨令牌与 5 套预设：纸墨金（默认）、素白、青瓷、胭脂、夜墨；每套含纸面 / 面板 / 卡片 / 轨道 / 金强调 / 墨色 / 分隔线，辅以 `paperMix` / `paperLuminance` / `paperIsDark` / `paperDarkVariant` / `paperReadableOn` / `paperCustomColors` 派生，保证深色变体、自定义三色与强调按钮文字对比度满足 WCAG AA（`onAccent` ≥ 4.5:1，三级文字 ≥ 3:1）。
- `core/theme/PaperThemeStore.ets` 单例以 `reader_chrome_theme_v1` 持久化「预设 / 跟随阅读主题 / 自定义底色·强调色·文字色」，`colors()` 按 `AppearanceStore.appDark` 自动取深色纸面变体，`publish()` 同时驱动阅读外壳 `Paper` 与全应用 `Palette`（`applyPaperPalette`），并通过 `AppearanceStore.setPaletteListener` 在深浅色或阅读主题变化时联动刷新；`applyAppPalette(id, dark)` 保留为旧入口，把历史 14 套主题 ID 映射到最接近的纸墨预设。
- `core/theme/Palette.ets` 默认值即纸墨金色板，`applyPaperPalette` 将纸面 / 金强调 / 墨色投射为 `bg`、`surface`、`accent`、`onAccent`、三级文字、危险色、`tint*`、热力图色阶与玻璃/光晕令牌；`cardShadow` 恒为透明，全应用（除 `GlowBackdrop` 柔光外）不再使用投影与霓虹渐变。
- 入口：「我的 → 外观与主题 → 应用主题」与「阅读设置 → 背景 → 界面主题」共用 `core/widgets/theme/PaperThemePicker.ets`（5 个预设卡、跟随阅读开关、底色 / 强调色 / 文字色三组 44vp 色块、实时预览、应用自定义、恢复纸墨金）；`features/reader/settings/PaperThemePanel.ets` 为阅读设置内的薄封装。新手清单也包含「挑选界面主题」步骤。
- 界面主题控制整个应用外壳与阅读工具栏；阅读页正文配色仍由 `ReaderThemes`（18 套预设 + 最多 24 套自定义）独立控制，开启「跟随阅读主题」时界面随正文主题同步。

### 首次欢迎过渡

协议同意且业务初始化完成后，首次进入主界面播放一次「欢迎使用」淡入/缩放过渡动画（`WelcomeTransition`，约 1.5 秒后自动淡出），按版本记录已显示状态到独立 `welcome_letter_v1` Preferences；持久化异常时安全降级不阻塞启动。已移除开发者信件、其独立页面与「我的 → 关于」入口。
实现：`core/help/WelcomeLetterStore.ets`、`core/widgets/WelcomeTransition.ets`、`pages/shell/AppShell.ets`。模型回归：`node --test tests/welcome-letter.test.cjs`。

### 新手教程

空书库提供「新手教程 · 试读示例书」，「我的 → 新手教程」可随时重看，不强制弹窗。教程覆盖本地导入、阅读工具、界面主题和本机加密备份边界，并可跳转数据与备份；不展示书源、账号或云同步入口。
「打开示例书」将内置原创 TXT 通过正常 `LibraryStore.importFile` 导入并打开正式阅读器，无需登录或联网；重复打开沿用内容哈希去重与已有进度，不重置书库，用户可自行移除。临时文件在成功或失败后清理；离开教程后迟到的导入结果不触发跳转。入口位于协议同意及业务初始化完成之后。
实现：`features/help/GettingStartedPage.ets`、`core/library/StarterBook.ets`、`rawfile/starter-book.txt`。模型回归：`node --test tests/starter-book.test.cjs`。

### 视觉与布局边界

- 内容实底、浮层玻璃：书封、正文、内容列表与设置项主体使用 `Palette.surface` / `Palette.bg`；仅 TabBar、滚动后顶栏、多选底条、阅读器上下浮层与半模态使用 `GlassKit` 解析的材质（API 26+ `ImmersiveMaterial`，旧系统 `BlurStyle` 降级）。
- 底部 3 个页签：首页、书库、我的；无发现页、无全局搜索页签、无书源管理。
- 书库使用封面网格，手机三列、格间距 12 vp；600 vp 起根据窗口可用宽度增加列数、格间距 20 vp，封面 ≤ 180 vp，书库内容最大宽度 1280 vp。设置 / 详情内容限宽 720 vp，统计限宽 960 vp，滚动与分页正文共用 720 vp 最大宽度。
- 书架网格书卡参考主流书架样式：封面采用 5:7 竖版比例，右上角深色半透明格式角标（EPUB / PDF / TXT / MD / HTML / CBZ），底部通栏半透明墨色进度带左侧显示「未读」「读完」或一位小数百分比（如 2.3%），书名在封面下居中单行省略；不再在书名下方重复进度行，列表视图仍保留文字进度与细进度轨。整理模式的拖动卡片使用同一封面比例与居中书名。
- 自定义主题可调整背景、文字、控制栏与强调色，提供实时预览、横向色板、颜色值输入与折叠 RGB 滑块；主题编辑、复制、顺序和删除放入原生菜单；正文与控制栏文字对比度至少 4.5:1。
- 半屏弹层在手机占窗口 50%、平板 75%，自适应小弹层使用 `SheetSize.FIT_CONTENT`，顶部 28 vp 圆角由系统容器绘制，带系统拖动横条，无关闭按钮；配置集中在 `NativeUI.sheetOptions()`、`compactSheetOptions()` 与 `chapterSheetOptions()`（目录默认 78% / 短边 ≥ 600vp 时 88% 窗口高，`detents` 可继续拉到全屏），`enableOutsideInteractive` 为 false。
- 安全与存储加固：加密备份使用 PBKDF2-HMAC-SHA256（210,000 次迭代 + 16 字节随机盐，格式 `DGENC2`，兼容解密旧 `DGENC1`，口令至少 8 位）；隐私锁改为加盐 PBKDF2 摘要、失败递增冷却（1 s / 5 s / 30 s / 5 分钟）、退到后台自动锁定并开启系统防截屏；整库备份统一为 200 MB 上限并前置校验；笔记超限或超过 1 MB 时显式报错而非静默丢弃；导入/导出改为 256 KB 固定窗口流式复制，文件夹扫描并发 stat（最多 8 路）且优先 `fs.stat(uri)`；EPUB 封面移出可清理的 `-assets` 目录保存于 `covers/<id>/`，旧封面启动后空闲回填；缓存设 300 MB LRU 配额自动回收，清理前逐项确认并说明不含封面；文档缓存元数据原子写并校验正文大小。
- 竖屏锁定：`core/theme/OrientationStore.ets` 以 `app_orientation_v1` Preferences 保存开关，在「我的 → 阅读偏好 → 阅读」中切换；开启时窗口固定 `window.Orientation.PORTRAIT`，关闭后 `AUTO_ROTATION_RESTRICTED` 跟随系统旋转锁定（系统锁定竖屏时保持竖屏）。启动时由 `EntryAbility` 恢复，写入失败回滚开关与方向。
- 封面优先显示自选图片，再显示 EPUB 原封面；失败回退到本地排版封面。EPUB 支持 cover-image、旧版 meta、guide 和 XHTML/SVG 中的栅格图片引用；缓存丢失时从原文件重新生成。图片选择上限 10 MiB / 32 MP。
- 阅读底栏的目录 / 书签与朗读 / 设置左右对称，中间显示当前章节和进度；按压回弹、统计柱高变化、阅读控制栏显隐与分页沿用原生动效，不为控制栏改变正文视口。

## 阅读器

### 翻页与自动阅读

- 4 种翻页模式：`scroll`（上下滚动）、`horizontalSlide`（水平滑动）、`coverSlide`（覆盖翻页）、`simulation`（仿真翻页，屏幕外离屏快照 + Canvas 折线/镜像纸背/投影的真卷页，屏内只绘制当前页）。设置入口 `ReaderSettingsSheet.ets` 文案「仿真翻页」。
- 翻页跟手：`ReaderPageMotion.current()` 在四种模式下都返回拖动位移（手指下的纸始终跟手），覆盖/仿真只让新页静止等待揭晓，往返两个方向对称；滚动、平移、覆盖、仿真共用同一套提交/回弹阈值（`commits`/`drag`）。
- 分页测量统一：`ReaderTextMeasure.create(ui, spec)` 的测量回调与 `ReaderLeafView` 使用同一 `constraintWidth`（vp 数值）、数值型 `lineHeight`/`letterSpacing`/`textIndent`、同一 `wordBreak` 与 `textAlign`，并传入列表/引用/CSS 缩进与行高倍率的精确 vp 值（按渲染相同的 `Math.round` 舍入）；`fontSize` 以 `vp` 字符串传入，避免系统字体缩放与正文 `maxFontScale(1)` 不一致；测量文本包含列表符号、引用边框 3vp、行内 run 的字号/加粗/字距折算宽度（含行内图宽）；表格行由 `ReaderTextMeasure.table` 逐格换算真实行高。`ReaderPagination` 先用行高单元估算上界再倍增/二分。
- 真实高度校准（不闪烁）：`ReaderLeafView` 以禁用交互的 `Scroll` 包住正文，`onAreaChange` 上报未被视口截断的自然高度；`ReaderPageTuner` 据此比较页面可用高度：溢出才立即收紧预算（正确性必需），放宽仅在「下页仍续排同一段且底部剩余超过 1.15 行」时把校准值缓存下来供下一次分页器构建使用、不重绘当前页；页签前/图片/表格前的正常留白一律忽略。`ReaderPageTuner.budget` 以几何可用高度（已含 8vp 页底安全）为硬上限，校准值只能 ≤ 0，杜绝正向校准把预算撑过实际绘制框而切掉末行；溢出分支放宽到 4 次/偏移、24 次/布局，放宽分支仍为 2 / 8。`ReaderPagedSurface.continuesParagraph` 判定续排，`stale` 检测在换页/跳转时才应用新的校准值；双页 `ReaderSpreadSurface` 仅保留收紧分支。
- 分页缓存与预取：`ReaderPagination.shared` 以完整排版签名为键缓存已分页章节（最多 24 章 LRU，含 `ReaderImageMetrics.revision`），翻页不重排；`ReaderPagedSurface` 预取相邻章后继续预暖下一章分页。
- 分页器收口与排版诊断：`ReaderPageSetup.create` 统一单页 / 双页分页器的签名顺序、预算（`ReaderInsets.available + ReaderPageTuner.cached`）、测量与表格回调，并把当前页面几何写入 `ReaderDiagState`；`ReaderPageTuner.history()` 以 24 条环形缓冲记录每次收紧 / 放宽决策。阅读设置第 6 个「诊断」页（`ReaderDiagnosticsPanel`）可导出 JSON 快照（屏幕 / 密度、系统版本、书章节页码与 24 字锚点、排版参数、页宽 / 页高 / 预算 / 校准、调谐历史；复制到剪贴板并写入 `filesDir/reader-diag-<时间>.json`，只保留最近 5 份），也可用 `ReaderPageAudit` 对当前章或前 12 章做静态分页自检（每页填充率、底部留白 > 1.15 行的页、下一块是否为表格 / 图片 / 分隔线 / 封面等整块内容）；自检基于排版测量值，不含原生渲染误差。
- 手势与菜单：点击正文任意位置即可唤出/收起控制栏。分页面、双页与滚动列表根节点绑定并行 `TapGesture`，即使 `Text` 的 `copyOption` 或 `Span.onClick` 消费了点击也能收到；`ReaderTapGate` 记录链接/标注/按钮等正文自身处理过的点击（320ms 抑制）与活动选区（再次点击先收起选区），左右 30%（双页 28%）翻页、中区切换菜单；点击处理延迟到子节点回调之后并 160ms 去重。左侧边缘 34%（双页 20%）区域上下拖动调节阅读亮度（`ReaderBrightness`，0.35–1.0，叠加柔和黑色遮罩，不写系统亮度），控制栏显示时不触发。
- 自动阅读（独立组件 `ReaderAutoReadControl.ets`）：1x / 2x / 3x 三档；按 `vm.pageCount` 估算平均每页字数并按真实分页推进，滚动模式按窗口高度参数化 `scrollStep`；`@Monitor('vm.pageNumber')` 在用户手动翻页时自动暂停，弹窗 / 离屏自动停止并清理定时器。
- 字号、字重、行距、段距、字间距与上下边距独立保存在 Preferences；排版变化定位包含原位置的页面，不使用页码作为持久化锚点。旧版 `reader_layout` 保存的平铺默认值（缩进 0、不对齐、行距 1.75、段距 10）通过 `ReaderLayout.restore(raw, true)` 与 `reader_layout_version` 一次性迁移为书籍化默认，用户自定义的边距、字距等保持不动。

### EPUB 插图放大

`ReaderImageViewer.ets` 为全屏图片查看器：点击 EPUB 插图段落（`ReaderPage.ets` 中 `this.zoomImage = paragraph.image`）打开，`objectFit(ImageFit.Contain)` 完整显示，支持 `PinchGesture` 捏合缩放与 `TapGesture({ count: 2 })` 双击切换缩放。

### 朗读与笔记

- `ReaderAloud` 使用 CoreSpeechKit 离线中文音色（13 凌小珊 / 21 凌飞哲），按 `AloudSentences` 句级切分连续播放，语速 0.75–2 倍；当前句在分页与滚动正文中蓝底高亮并自动跟随，暂停、手动跳转、设置弹层、后台与退出取消旧请求，只有播放完成回调可推进；暂停/离开阅读页时把当前句偏移写入 `LibraryStore.saveAloudOffset`（`aloud_pos_<bookId>`），再次点朗读优先续读上次断点。不提供后台播放或云语音。
- 朗读前经 `core/library/AloudText` 规范化：引号、书名号、项目符号等排版符号静默，长破折号 / 省略号转为停顿，单词内撇号保留，纯标点段落跳过；进度回调用规范化后的原文偏移。
- `ReadingBookmark` 保存规范化正文的 UTF-16 偏移、章节与摘录；`TextSearch` 在连续分块边界上查找，按原文偏移返回结果，最多 200 处，过期搜索可取消。
- `core/reading/ReadingStore` 每 15 秒记账、进入后台或隐藏正文时结算；设置、目录与搜索弹层不计时。30 秒以上的时钟间隔不计为阅读，午夜按本机日期拆分；每个阅读页持有独立所有者标记，旧页面不能暂停新的阅读页。
- 笔记中心 `NotesCenterPage` 统一管理 TXT / EPUB / PDF 的划线与想法，支持按书筛选与 Markdown / JSON 导出。

## 状态与持久化

- `core/theme/AppearanceStore` 保存应用主题、深浅色、阅读主题、字体偏好与最多 24 套自定义阅读主题；串行快照写入，成功后更新界面，失败恢复 Preferences 缓存。删除当前主题回退白天，旧预设偏好和可用自定义记录可安全恢复。
- `core/library/LibraryStore` 拥有书籍、阅读偏好与书签，元数据写入串行队列；保存失败恢复 Preferences 缓存。`BookItem` 保持不可变；位置写入在队列执行时读取最新元数据，编辑书名与后台保存不会互相覆盖。
- TXT 解码与索引、EPUB 解包与正文解析在 TaskPool 中执行，返回普通数据快照，任务失败明确报错，不回退 UI 线程执行。
- `core/theme/ThemeStudioStore` 持久化个人形象（`appName`、`appIcon`、`backgroundImage`、`backgroundOpacity`，偏好名 `theme_studio_v1`），图片经 `ImageAssets` 压缩后存 `filesDir/theme/`；`ThemeBackdrop` 覆盖所有页面底层，`AppIdentityIcon` 统一渲染自定义或默认图标；`PersonalizationPage` 提供选图 + 透明度滑块（10%–100%）+ 重置。
- `ThemeStudioStore` 同时保存 `readerBackgroundImage` / `readerBackgroundOpacity`（`theme_studio_v1`，state version 2）；`ReaderBackdrop` 铺在 `ReaderPage` 底层，翻页 `ReaderPagedSurface` / `ReaderLeafView` 依据 `transparentBackground` 透明化；`ReaderBackgroundPanel` 提供图片选择、移除与 10%–100% 透明度滑块。
- 纸墨金 UI 语言（`core/theme/PaperInk.ets`）：可观察的 `PaperTokens` 单例（`@ObservedV2` + `@Trace`），默认暖米纸面、橄榄金强调、墨色文字、20vp 圆角白卡片与极淡分隔线；经 `PaperThemeStore` 统一驱动全应用 `Palette`（见上「全应用统一纸墨主题」），`PaperThemePanel` 入口在「背景」页签。所有纸墨表面不使用投影，以 hairline 与色阶分层；`settings/PaperWidgets.ets` 提供 `PaperRow` / `PaperMore` / `PaperCapsule` / `PaperToggle` / `PaperCardTitle` 统一行式控件。参考界面的辨识元素全部落地：预设名 + 模板提示 + 恢复默认圆钮的头部、6 个滑动胶囊页签、金色填充到当前值且带白色数值气泡与轨道内 −/+ 的滑块（`ReaderLayoutControl`）、底部 4 个无底框等距工具图标 + 金色进度轨（`ReaderToolDock`）、目录页书籍信息头与「目录 / 笔记 / 书签」分段及右侧「倒序 / 折叠 / 定位」深色悬浮胶囊（`ReaderChapterDock`）。
- 阅读设置六页（页面 / 背景 / 文字 / 段落 / 翻页 / 诊断，页签统一两字标签）：`ReaderSettingsSheet` 46vp 胶囊页签带滑动选中胶囊（240ms `EaseOut`）、新面板 120ms 淡入，实色面板不叠玻璃；`onAreaChange` 实测面板高度把滚动视口贴合内容（220ms 高度动画），短页签不再留下大片空白玻璃；`ReaderSettingsCard` 内边距与间距统一收紧、六个面板分节标签改为强调色小竖条 + 短标题、文字预览精简两行，各处衔接连续。`NativeUI.readerSheetOptions`（68%/86% 面板高度）、`ReaderLayoutControl` 44vp 步进与 `SliderInteraction.SLIDE_ONLY` 防误触保持不变；「诊断」页导出排版快照并提供分页自检。
- 液态玻璃不透明度在 `AppearancePage → 视觉材质` 与阅读背景页均可调（10%–95%，`previewGlassOpacity` + `setGlassOpacity`）；`GlassKit.backgroundEffect` 统一联动模糊半径、饱和度、亮度与 `surfaceTint` 回退色。
- 桌面图标与名称通过 `scripts/apply-brand.py` 在构建前写入分层图标与字符串资源。
- 全仓按钮 / 开关 / 滑块 / 复选框读取 `Palette.accent`、`onAccent`、`danger`、`dangerSoft`，不残留系统默认强调蓝；`scripts/check-brand-hygiene.cjs` 拦截竞品词与官方宣称。
- `core/fonts/FontStore` 提供内置开源字体（霞鹜文楷、思源宋体，首次启动从 rawfile 复制到私有目录注册）、系统字体与本机导入 TTF / OTF（≤ 32 MB，最多 16 个自定义）；启动校验 SFNT 表边界与 SHA-256，缺失或损坏回退系统字体；不联网下载字体。EPUB 内嵌字体每本最多解析 16 个、单个 ≤ 24 MB、合计 ≤ 64 MB，支持 TTF / OTF / TTC / WOFF1（统一转为 SFNT 后校验）与 IDPF / Adobe 字体混淆还原，并按 CSS `font-family` 映射到正文 run。界面字号「小 / 标准 / 大 / 特大」经 `AppearanceStore.uiFontScale`（0.85–1.25）由平台 `setFontSizeScale` 全局生效，阅读正文通过 `minFontScale/maxFontScale` 与分页测量保持独立。
- `core/privacy/PrivacyLockStore` 仅持久化 `SHA-256("dusk:" + pin)` 摘要（PIN 规则 `^\d{4,8}$`）；不保存明文 PIN。「我的 → 隐私书架」进入 `PrivacyLockPage` 开启 / 关闭 / 立即锁定，锁定时 `AppShell` 显示全屏 `PrivacyLockOverlay`。
- `core/backup/BackupCipher` 使用 AES-256-GCM，密钥由 `SHA-256("dusk-backup:" + password)` 派生，不保存口令；密文格式 `DGENC1 + IV(12) + ciphertext + authTag(16)`。

## 本地备份与容量上限

- 单书导入上限 96 MiB；整库备份 / 恢复上限 400 MB；EPUB ZIP 支持 ZIP64，单条目上限 64 MB、展开总量上限 512 MB、条目数上限 20000。
- EPUB 解析保留行内样式（粗体 / 斜体 / 下划线 / 上下标 / 字号缩放 / 字距 / 字体族 / 链接 / 行内图片）、列表层级与符号、引用块、分隔线、表格行列与表头、代码块与嵌入字体；CSS 支持复杂选择器（后代 / 子代 / 相邻与通用兄弟、属性选择器、结构伪类、`:not`）、`@media` 查询、`@import` 内联、盒模型间距、`line-height`、`letter-spacing`、`text-transform`、`word-break`、`font-family` 与块级化 `float` / `position` / 多列声明；目录为可展开 / 收起的层级树，默认展开当前章节路径，折叠状态按书持久化并在章节变化时自动展开祖先链，超过 24 章可筛选；脚注独立收集并可弹层查看。固定版式（`rendition:layout=pre-paginated`）按 spine 记录每页原始视口，`ReaderFixedHtml` 将页面编译为自包含离线 HTML（内联样式表与 `@import`、图片 / 字体转 data URI、移除脚本与事件属性），`ReaderFixedSurface` 用关闭 JavaScript / 文件访问 / 网络的系统 Web 组件按页等比缩放渲染，翻页、进度与目录由原生层接管；每页至少保留一个稳定段落锚点，解析缓存 `DKC5` 持久化固定页表（含 `spread` 提示与原书页码 `label`）、`rendition:spread` 模式、封面标记与字体变体字段；固定版式翻页以 `onPageEnd` 确认为准并带 2.5 秒看门狗与渐显过渡，预取与直接加载共用 6 页 LRU，失败页可重试或一键切滚动模式；页内链接改写为 `dglink://` 由 `onLoadIntercept` 交回原生（内链定位 spine 页、外链离线提示），不启用 JavaScript；宽屏横屏双页并排并按 OPF 跨页提示分组；色调支持跟随主题 / 原色 / 柔和 / 夜间并持久化。
- 列表目录 `ReaderChapterList` 使用 `ReaderChapterTree` 计算子树范围与当前路径：有子级的标题显示折叠箭头，可逐级展开 / 收起，`ForEach` 键包含展开状态，当前章节在切换文档后自动展开并定位；展开状态写入 `LibraryStore.saveTocState`（全部展开写 `-1` 标记）。
- 划线与正文联动：`ReadingNote` 记录 `offset` 与 `endOffset`（旧数据兼容为 `endOffset == offset` 不回显），`core/reading/ReaderNoteMarks` 把笔记与朗读句范围切成带背景 / 下划线的文本切片（切片带 `noteId`，点击回显标注）；`ReaderLeafView` 与 `ReaderScrollContent` 用 `onTextSelectionChange` 回传选区并弹出 `ReaderSelectionBar`（高亮 / 下划线 / 写想法 / 复制 / 朗读），点击已有标注打开 `ReaderNoteEditor` 浮层（改类型、换色、改想法、复制摘录、删除）。
- 搜索增强：`TextSearch.fold` 将全角 ASCII 与全角空格折叠为半角（1:1 保持偏移，大小写不敏感）；搜索弹层记录最近 8 条历史（`duskglow_reader_tools_v1` / `reader_search_history_v1`），结果按章节分组，点击结果回写历史；`ReaderToolsSheet` 支持章节/书签/笔记/搜索切换。
- 图像型 EPUB：`ReaderImageBook.isImageHeavy` 判定以整页图片为主、文字极少的书（至少 3 张图、图片占块数 60% 以上、文字 ≤ 每图 140 字），滚动模式改走 `ReaderComicContent`（`List` + `LazyForEach` 的连续图带，按 `ReaderImageMetrics` 比例计算高度，夜间压暗，右下角页码，点击呼出控制栏，滚动即更新阅读位置）。
- 自适应页边距：`core/library/ReaderMarginFit` 按窗口宽高、状态栏与底栏避让、横屏矮窗与图片占比计算默认边距；`ReaderViewModel.applyAutoMargins()` 在无按书自定义排版时生效，`resetLayout()` 清除按书覆盖后回归自适应。
- 朗读：`ReaderAloud` 按 `AloudSentences` 分句发送（每句独立 requestId），`sentenceStart/sentenceEnd` 驱动句级高亮与滚动 / 翻页跟随，`setSleepTimer` 支持 15 / 30 / 60 分钟定时停止并显示倒计时。
- 宽屏双页：`ResponsiveLayout.spreadEligible`（宽 ≥ 840、高 ≥ 480 且横屏）下，重排模式使用 `ReaderSpreadSurface`（同一分页器半宽双叶并排、统一测量与签名缓存），固定版式使用 `ReaderFixedSpreadSurface`（双 Web 引擎并排；`FixedSpread.groups` 按 OPF `page-spread-left/right/center` 分组，`rendition:spread=none` 强制单页，翻页按跨页步进）。
- 表格：分页与滚动模式表格行包裹横向 `Scroll`，单元格最小宽度 88vp；分页拆分时在新页顶部重复当前表头。
- `LibraryBackup` 使用原生 zlib 压缩书籍原文件、自选封面与 `manifest.json`；可选开启口令加密（`DataPage.ets` 的「加密备份」开关）。文件合计上限 400 MB。
- 恢复先验证 ZIP 目录、CRC、文件名白名单和每本原文件 SHA-256；加密备份先校验 magic 与 GCM 认证标签，再按相同流程合并导入，不把不受信任的 ZIP 路径直接解压到磁盘。
- 已有书籍的进度和封面保留，书签按书籍 / 偏移去重，同日同书阅读时长取较大值；恢复可重复执行，不会清空已有书架。
- 备份包含 TXT / EPUB / PDF 原文件、进度、书签、划线笔记和阅读时长；字体、阅读偏好、隐私锁 PIN 与备份口令不在格式内。备份文件名前缀 `DuskGlow-*`；本格式不是 WebDAV 备份，也不是云同步。
- `core/sync/CacheCleaner` 仅扫描并清理本机可重建缓存（临时备份与导出、EPUB 图片缓存、解析与排版缓存 `<id>.dgc`/`.meta`、旧版本下载字体残留、本机临时缓存），严格保护书籍原文件（`*.txt`/`*.epub`）、封面、阅读账本与本机导入字体。
- 章末卡片：滚动模式在正文末尾追加 `ReaderChapterEnd`（“本章读完 / 全书读完” + 下一章 / 目录 / 笔记入口），与目录、笔记面板联动。

## 协议与隐私门禁

- `core/legal/LegalStore` 从 `rawfile/legal/documents.json` 读取 6 份离线文档（`terms`、`disclaimer`、`privacy`、`privacyChoices`、`third-party-services`、`licenses`，版本 `2026-12-29.8`），以需同意的 2 份（`terms`、`privacy`）计算 SHA-256 并保存本机同意记录；`disclaimer` 明确个人自用、非官方、无担保、AGPL-3.0 义务、字体许可、商标与用词声明。
- `app/AppStartup` 仅在记录有效或明确同意成功落盘后初始化 `FontStore`、`LibraryStore`、`ReadingStore`、`WelcomeLetterStore`；根页隔离业务 Navigation，拒绝退出、重要正文变化重新同意，查看内置协议不联网。
- 「我的 → 协议与隐私」提供完整离线正文；撤回同意清空路由并返回协议页，保留本地书库。
- `entry/serialization-obfuscation-rules.txt` 保留离线协议、Preferences 及备份的 JSON 字段名与 `@Monitor` 路径；`node scripts/release-contracts.cjs --verify-cache` 核对 release 构建映射。

## 验收与已知边界

- 架构护栏：`node scripts/check-architecture.cjs`（分层依赖、函数/文件预算、禁止网络入口）。
- 解析缓存：`core/library/TextCache.ets` 以 `DKC5` 版本化行格式保存解析后的段落、章节、目录、脚注、内嵌字体（含字重 / 斜体变体）与固定版式页表（含整页封面标记），`ReadingWorker.cacheTextFile` / `EpubStore.openEpub` 在 worker 内解析并落盘，只把元数据回传主线程，绕开 taskpool 16 MB 序列化上限；再次打开直接读缓存。
- 纯模型与契约回归：`node --test tests/*.test.cjs`（291 项通过），覆盖主题对比度、单机离线口径、仿真翻页、自动阅读、图片查看、隐私锁、加密备份、EPUB ZIP、固定版式与整页封面、CSS 选择器与字体容器（含字重 / 斜体变体）、目录折叠、自适应页边距、句子切分、笔记区间切片、书架组织、法律同意与发布元数据、分页测量系数与行高、真实高度调谐历史、分页自检与诊断快照格式。
- 构建：`hvigorw assembleHap --no-daemon` 与 `-p buildMode=release` 均编译通过；未签名 HAP 需用户自行签名后安装。

**尚未覆盖 / 明确不做**：在线书源（ORSP / Legado）、在线书城、账号登录、AI 联网调用与伴读（红线）；MOBI / AZW3、Komga、桌面服务卡片、完整 i18n 与全量硬编码令牌化；EPUB 句子高亮与宽屏双页已覆盖（固定版式 `page-spread-left/right/center` 与 `rendition:spread=none` 已支持；图像型 EPUB 自动切换为连续图带模式；静态图与手势已覆盖四种翻页模式）；音量键翻页受系统音量键优先处理限制，保留偏好开关但以点击热区 / 滑动 / 方向键等价替代；2in1 / 分屏 / 悬浮窗仅完成配置，尚未真机回归。EPUB 边界：带 DRM 加密的正文章节仍会被阻止打开；WOFF2 字体需 Brotli 解压，当前跳过该字体并回退后续 `src`；重排模式对浮动与多列只做块级化与声明解析，不实现图文环绕和容器级分栏（固定版式页面中的这些样式由 Web 引擎完整渲染）；固定版式页内链与脚注跳转已支持（`dglink://` 拦截），但固定版式页面内的正文划线仍限重排 / 滚动模式；代码块保持软换行，不做横向滚动；固定版式原书页码 `label` 显示、`page-list` 导航、固定版式页内划线、笔记 Markdown 导出、离线词典查词、阅读状态/评分/标签、Markdown/HTML 导入与 CBZ 漫画包导入、宽屏分栏书架、系统分享导入、云同步（WebDAV，默认关闭、显式开启、端到端加密）与自动备份均已实现；桌面服务卡片未做；音量键翻页为平台边界。
