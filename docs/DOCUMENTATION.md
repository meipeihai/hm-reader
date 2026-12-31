# 文档维护指南

这份文件回答一个问题：**要写的东西应该放在哪个文件里？**

## 一、文档地图

| 你要写的内容 | 放到这里 | 不要放到这里 |
| --- | --- | --- |
| 架构分层、依赖方向、铁律、可执行护栏 | `ARCHITECTURE.md` | 不要写进 README |
| 功能现状、交互边界、存储边界、**哪些没做** | `CORE_FEATURES.md` | 不要把功能清单塞进 README |
| 视觉体系、统一纸墨界面主题（5 预设 + 自定义 + 跟随阅读）、共享组件索引 | `DESIGN.md` | 不要写业务数据结构 |
| 怎么构建、怎么签名、怎么校验、环境配置 | `README.md` | 不要写架构规则 |
| 跨会话开发上下文与后续修改指引 | `PROJECT_CONTEXT.md` | 不要写一次性任务记录 |
| 安全边界与漏洞报告渠道 | `SECURITY.md` | 不要公开可利用细节 |
| **文档该写哪里、按什么格式写** | `docs/DOCUMENTATION.md`（本文件） | — |

一句话记忆：

```text
ARCHITECTURE  = 空间维度（怎么组织）
CORE_FEATURES = 能力维度（现在能做什么、不能做什么）
DESIGN        = 视觉维度（纸墨界面主题与组件边界）
README        = 上手维度（构建、签名、校验）
```

## 二、同步规则

| 改动 | 必须同步 |
| --- | --- |
| 新增 / 删除功能 | `CORE_FEATURES.md` + 对应测试 |
| 分层、依赖方向、护栏变化 | `ARCHITECTURE.md` + `scripts/check-architecture.cjs` |
| 界面主题、色板或视觉令牌变化 | `DESIGN.md` + `tests/app-themes.test.cjs` + `tests/unified-theme.test.cjs` |
| 构建 / 安装 / 签名流程变化 | `README.md` + `PROJECT_CONTEXT.md` |
| 离线协议正文或版本变化 | `entry/src/main/resources/rawfile/legal/documents.json` + `tests/legal-consent.test.cjs` |
| 序列化模型变化 | `node scripts/release-contracts.cjs --write` + release 构建后 `--verify-cache` |

**判断标准**：如果一个新人只看这一个文件会产生错误理解，就必须同步。

## 三、证据分级（写任何“已验证”前先对照）

| 层级 | 证据形式 | 能证明什么 | 不能证明什么 |
| --- | --- | --- | --- |
| L1 模型测试 | `node --test tests/*.test.cjs` | 纯函数与状态机的正确性 | UI、系统 Kit、设备行为 |
| L2 构建 | `hvigorw assembleHap` / `-p buildMode=release` | ArkTS 类型、资源完整与混淆契约 | 运行时行为 |
| L3 设备 | `hdc`、模拟器 / 真机操作 | 端到端真实行为 | 其他设备与系统版本 |

写“已验证”时必须标明层级。例如：

- ✅ 正确：`node --test` 291/291 通过（L1）；`hvigorw assembleHap` BUILD SUCCESSFUL（L2）。
- ❌ 错误：构建通过，功能正常（L2 不能证明功能）。
- ❌ 错误：未签名 HAP 可直接安装（需用户自行签名，尚无真机安装证据）。

## 四、代码与文档的一致性红线

| 漂移点 | 核对方法 |
| --- | --- |
| 底部页签与路由 | 对照 `pages/shell/ShellTabs.ets` 与 `core/router/AppRouter.ets`，不得再写发现页 / 书源 / WebDAV 路由 |
| 离线边界 | 以 `entry/src/main/module.json5` 与 `tests/offline-features.test.cjs` 为准，禁止 resurrect 网络入口 |
| 界面主题预设与投射 | 以 `core/theme/PaperInk.ets` 的 `PAPER_THEME_PRESETS`、`Palette.ets` 的 `applyPaperPalette` 与 `tests/unified-theme.test.cjs` 为准；`AppThemes.ets` 仅作旧 ID 兼容映射 |
| 容量上限 | 以 `LibraryStore.ets`、`EpubZip.ets`、`LibraryBackup.ets` 常量为准 |
| 依赖方向与函数 / 文件预算 | `node scripts/check-architecture.cjs`（会失败，不靠人眼） |
| 序列化字段 | `node scripts/release-contracts.cjs`（release 混淆会破坏 JSON 契约） |
| 法律文档口径 | 以 `rawfile/legal/documents.json` 为唯一来源，且必须与单机离线边界一致 |

## 五、提交前自查清单

- [ ] 内容放在文档地图指定的文件里，没有放错位置。
- [ ] 如果改了功能边界，`CORE_FEATURES.md` 已同步。
- [ ] 如果改了架构约束，`ARCHITECTURE.md` 已同步且护栏通过。
- [ ] 没有写入密钥、账号、第三方书源、Cookie、正文或过时在线服务描述。
- [ ] “已验证”标注了证据层级，没有把 L1/L2 说成端到端可用。
- [ ] 新增持久化字段后已更新发布契约并核对 release 混淆缓存。
