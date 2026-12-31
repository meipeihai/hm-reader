# 安全政策（Security Policy）

## 安全边界

harmony-reader 为**离线优先**阅读器：无书源引擎、无在线书城、无在线字体下载、无账号系统、无统计与广告 SDK。`module.json5` 仅申请 `ohos.permission.INTERNET`（可选 WebDAV 云同步）与 `ohos.permission.FILE_ACCESS_PERSIST` 两项权限；网络请求只存在于 `core/sync`（用户显式配置的 WebDAV 云同步，默认关闭），书籍原文不上传云端。本机安全边界主要包括：

- 导入文件时 ZIP 路径穿越、解压炸弹与 CRC 校验；
- EPUB XML / CSS 的有限解析与资源上限；
- 备份与云同步的 AES-256-GCM 加密封套（`DGENC2`，PBKDF2-HMAC-SHA256 密钥派生）与 PIN 摘要（加盐 PBKDF2-HMAC-SHA256）实现；
- 本机私有目录与 Preferences 的数据保护。

## 报告安全漏洞

如果你发现了安全漏洞（例如 ZIP 路径穿越、备份加密实现缺陷、PIN 绕过或任意文件读写等）：

- **请勿直接在公开 Issue 中披露可利用的漏洞细节、个人书籍内容或备份口令**。
- 请优先使用 GitHub 仓库的 **Security Advisories（Private vulnerability reporting）** 私密提交漏洞报告，或先通过 Issue 请求建立私密沟通渠道。
- 请尽量提供复现步骤、受影响的文件 / 模块与预期修复建议。

## 开源安全基线

本仓库通过 `scripts/check-oss-hygiene.cjs`、`scripts/check-architecture.cjs` 与 `tests/oss-hygiene.test.cjs`、`tests/offline-features.test.cjs` 持续校验：不残留签名材料、密钥、个人路径、私有服务接口；除 `core/sync`（可选 WebDAV 云同步）外不引入任何网络客户端或下载入口。
