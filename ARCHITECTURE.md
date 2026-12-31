# 阅读 架构规则

> harmony-reader（基于元知 Origo X 二次开发）· 鸿蒙原生**离线优先**版。本文件是分层契约，改代码前先读这里。
> 目标：功能持续加进来时，每个文件仍然只有一件事；任何改动都不得把网络能力带回应用。

## 分层

```text
entry/src/main/ets/
├── entryability/   壳：UIAbility、窗口、沉浸式避让区。不含任何业务。
├── app/            窗口环境（AppEnv）、版本常量（AppInfo）与启动编排（AppStartup）。业务状态仍由 core service 拥有。
├── core/           基础设施，可被所有 features 引用，但绝不反向依赖 features。
│   ├── theme/      纸墨主题（PaperInk/PaperThemeStore）、统一 Palette、旧 AppThemes 兼容、18 套阅读主题、自定义主题、原生材质/动效与 API 版本保护。
│   ├── fonts/      纯离线字体目录（系统字体 + 本机导入 TTF/OTF）、SFNT 校验、注册与两个字体域的偏好。
│   ├── legal/      离线协议、同意记录与校验；仅在明确同意成功落盘后开放启动。
│   ├── privacy/    隐私书架 PIN 锁：只保存加盐 PBKDF2-HMAC-SHA256 摘要，不保存明文。
│   ├── router/     全局 NavPathStack 与路由名。跳转只走 AppRouter。
│   ├── library/    本地书籍模型、文件副本、Preferences 元数据、TXT/EPUB 解析、翻页模式与下载队列（仅本地导入）。
│   ├── reading/    前台阅读时长记账、日期拆分、每日目标与划线笔记。
│   ├── backup/     本机书库 ZIP、AES-256-GCM 口令加密封套、清单校验与合并恢复、阅读数据导出。
│   ├── files/      有界文件读写与文本编码。
│   ├── sync/       本机缓存扫描与安全清理（纯本地，无同步客户端）。
│   └── widgets/    跨 feature 复用的纯展示组件。
└── features/       业务功能，feature-first。feature 之间禁止互相 import。
    ├── shelf/      书架（Page + ViewModel 同目录，私有组件不外挪）
    ├── reader/     共享阅读会话、本地 TXT/EPUB/PDF 全屏正文、分页、仿真翻页、自动阅读、图片放大、设置、书签、搜索与系统朗读
    ├── stats/      真实阅读时长、连续天数与 24h 热力图
    ├── mine/       我的
    ├── privacy/    启动 PIN 解锁浮层
    ├── legal/      首次协议页、离线正文、协议目录与撤回同意
    ├── home/       首页阅读仪表盘
    ├── notes/      划线笔记中心
    ├── help/       新手教程、关于与支持
    └── settings/   外观与统一纸墨界面主题、字体、阅读主题、布局、隐私锁、数据与备份、缓存管理
```

## 四条铁律

1. **依赖方向**：`features → core`、`features → app`；`core` 不认识 `features`；`features` 互不认识。
2. **状态归属**：页面状态放本 feature 的 ViewModel（`@ObservedV2` + `@Trace`）；跨页面共享的数据放专门的 service（如 `core/library/LibraryStore`、`core/theme/AppearanceStore`），不塞 AppStorage/AppEnv。
3. **组件纯度**：`core/widgets` 下的组件只接收 `@Param` 数据、只回调事件，不订阅业务数据。
4. **离线优先**：网络入口收敛于 `core/sync/`（用户显式配置、默认关闭的可选 WebDAV 云同步，架构护栏唯一放行处）；其余源码禁止 `@ohos.net.http`、`@kit.NetworkKit`、`request.downloadFile`、在线书源、在线书城与账号系统。协议正文中的外链只允许在用户同意后调起系统浏览器查看开源仓库，不构成应用内联网能力。

## 可执行护栏

提交前运行：

```sh
node scripts/check-architecture.cjs
node scripts/check-oss-hygiene.cjs
node scripts/release-contracts.cjs
node --test tests/*.test.cjs
```

- `check-architecture.cjs` 强制单向依赖、函数 ≤ 50 行、文件行数预算（默认 400 行），且禁止全仓出现 HTTP 客户端与网络下载入口；存量超标只能进入 `scripts/architecture-baseline.json` 且**只减不增**（当前 2 项基线：`AppearanceStore.ets` 519 行、`ReaderPage.ets` 427 行）。
- `check-oss-hygiene.cjs` 校验不残留签名凭据、私钥、个人路径与私有服务接口；`build-profile.json5` 中 `signingConfigs` 必须为空数组。
- `release-contracts.cjs` 从 `core/**` 的 interface/class 字段、`@Monitor` 路径与 `legal/documents.json` 键生成 `serialization-obfuscation-rules.txt`；release 构建后以 `--verify-cache` 核对 `entry-nameCache.json` 未重命名契约字段。

## 组件写法约定

- 新组件一律 `@ComponentV2` + `@Local`/`@Param`；跨组件可观察模型用 `@ObservedV2` + `@Trace`。不用 V1 装饰器。
- 应用外壳颜色/间距/字号引用响应式 `Palette` 与 `Tokens`；阅读正文引用 `ReaderTokens` / `ReaderThemes`。
- `padding/margin` 用 `{ left/right/top/bottom }`，ArkTS 不认 `horizontal/vertical`。
- `@Param` 不得命名为 ArkUI 内置属性（如 `height`；`GlowBackdrop.ets` 使用 `washHeight`、`NeonProgressRail` 使用 `railHeight`）。
- `bindSheet` 内容依赖 ViewModel 时直接传入可观察 VM，不拷贝瞬时数组；ForEach 行的展示值会变化时，key 必须包含该值，否则 ArkUI 复用节点会保留旧文案。
- 依赖状态变化的复用控件使用 `@ComponentV2` + `@Param`/`@Event`；按值调用 `@Builder` 不会随参数更新而刷新。
- 空 `catch` 必须记录日志或给出可恢复提示，不得静默吞掉异常。

## 里程碑（离线版现状）

1. ✅ 全应用统一纸墨界面主题（5 预设 + 自定义 + 跟随阅读）+ 18 套阅读主题，3 页签（首页 / 书库 / 我的），API 26 沉浸光感页签与旧系统回退。
2. ✅ 本地 TXT / EPUB 2/3 / PDF 导入、私有文件 + Preferences 书架、滚动 / 水平滑动 / 覆盖 / 仿真翻页、续读。
3. ✅ 书签、划线与想法笔记、正文搜索、系统离线朗读、按真实分页推进的自动阅读、EPUB 插图放大查看。
4. ✅ 隐私书架 PIN 锁、AES-256-GCM 加密 ZIP 备份、Markdown / JSON 导出、阅读统计与每日目标、手机 / 平板 / 2in1 适配。

## 原生 UI 约定

- 根页负责系统 Navigation、Tabs、页签标题与路由注册，不实现 feature 业务；底部 3 个页签，不再有发现页与搜索页签。
- 使用系统 SymbolGlyph、Search、Select、Button、Progress、NavDestination 和 bindSheet；不通过 WebView 或图片模拟系统控件。
- `AppearanceStore` 管理 APP 深浅色与当前应用主题，调用 `applyAppPalette()` 更新响应式 `Palette`；阅读使用独立 `ReaderThemes` 配色，不改正文护眼配色。
- 应用字体由 `FontStore` 在 `loadContent` 完成后注册并调用 `ApplicationContext.setFont`；仅系统字体与本机导入 TTF/OTF，正文 Text 显式设置阅读字体族，`MeasureUtils` 使用相同字体与回退链。
- 字体文件在私有目录保存，启动校验大小、SFNT 表边界与 SHA-256，缺失或损坏回退系统字体；导入先复制到私有有界缓冲区并校验，再哈希、注册；不向哈希与复制 API 传外部 URI。
- `core/theme/NativeUI` 统一包装 API 26 材质和悬浮页签，先检查 `deviceInfo.apiAvailable('26.0.0')`，旧系统保留标准 Tabs。
- 书架使用 GridRow / GridCol 排版，由外层 Scroll 统一滚动，避免嵌套滚动截断最后一排；手机三列，600 vp 起按窗口可用宽度增加列数，书库内容最大宽度 1280 vp。
- 正文使用原生 Text / List / LazyForEach，章节与正文均惰性渲染；单个长行按 400 个 UTF-16 单元拆分，避免超大布局节点。
- 文件选择器授权期间复制到私有目录，按原文件 SHA-256 去重；先完成文件与元数据保存再通知书架。
- 续读位置采用解码和换行规范化后的字符偏移；滚动保存首个可见段落，分页保存页首字符，允许在段内恢复。排版变化定位包含原位置的页面，不使用页码作为持久化锚点。
- 分页使用 UIContext / MeasureUtils 和正文相同的字号、字重、行距、字间距、边距，按章节保留最多五份缓存；长章节让出 UI 线程，布局失效时取消旧任务。
- 水平滑动移动两张页面；仿真翻页使用离屏快照 + Canvas 合成折线、镜像纸背与投影（真卷页），继承松手速度；快照不可用时回退覆盖动画。相邻页在手势开始前准备，松手后才提交位置；取消或书籍边界不得推进位置。
- 自动阅读由 `ReaderAutoReadControl` 按 `vm.pageCount` 估算每页字数并按真实分页推进，监听 `vm.pageNumber` 在用户手动翻页时自动暂停。
- `ReaderSession` 拥有排版、字号、翻页方式、分页位置与偏好持久化；`ReaderViewModel` 负责本地书文档与书库进度。
- EPUB 基础设施拆为 EpubZip（ZIP 索引、按需有界解压、CRC）、EpubXml（有界 XML 与包内路径）、EpubDocument（OPF / spine / nav / NCX / XHTML 索引）和 EpubStore（私有栅格图片）。正文转换成统一 TextDocument，翻页和续读不另建一套状态。
- EPUB 目录只保留有内容的、按正文索引排序且不重复的锚点；图片占一个稳定字符锚点，点击插图进入全屏 `ReaderImageViewer` 缩放查看。导入先保存原文件和图片，最后写书架元数据，失败清理尚未提交的文件。
- 阅读控制栏只作为 Stack 覆盖层收放；正文视口、padding 和滚动锚点不依赖控制栏显隐，呼出时不得挤动正文。
