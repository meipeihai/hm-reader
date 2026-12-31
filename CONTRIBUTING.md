# 参与贡献（Contributing）

感谢你关注并为 **harmony-reader（基于元知 Origo X 鸿蒙开源版二次开发）** 贡献代码或文档！

## 开发约定

1. **遵循分层边界**：详见 [ARCHITECTURE.md](ARCHITECTURE.md)。
   - `features/*` 只能依赖 `core/*` 与 `app/*`，禁止 feature 之间互相 import。
   - `core/*` 禁止反向依赖 `features/*`、`app/*`、`pages/*` 或 `entryability/*`。
   - 新组件统一使用 ArkUI V2 装饰器（`@ComponentV2`、`@Local`、`@Param`、`@ObservedV2`、`@Trace`），外壳颜色/间距/字号引用响应式 `Palette` 与 `Tokens`，正文引用 `ReaderTokens`。
2. **保持纯单机离线边界**：
   - 严禁引入 `ohos.permission.INTERNET`、`@ohos.net.http`、`@kit.NetworkKit`、`request.downloadFile` 或任何在线书源 / 网盘 / 同步 / 在线字体下载能力；架构护栏会直接拒绝。
   - 严禁提交签名证书（`*.p12`、`*.p7b`、`*.cer`）、密码、密钥、个人路径或第三方未授权内容。
   - 严禁向 `build-profile.json5` 写入真实签名凭据；本地调试签名放在仓库外部文件。
3. **提交前必跑检查**：
   ```bash
   node scripts/release-contracts.cjs --write
   node scripts/check-oss-hygiene.cjs
   node scripts/check-architecture.cjs
   node scripts/release-contracts.cjs --verify-cache   # release 构建后
   node --test tests/*.test.cjs
   ```
   若修改了 ArkTS 代码，请同时执行 `hvigorw assembleHap --no-daemon` 与 `-p buildMode=release` 确认可正常编译且混淆契约未破坏。

## 许可协议与 CLA

- 本开源仓库源代码遵循 [GNU AGPLv3](LICENSE) 开源协议，并保留上游元知 Origo X 致谢。
- 提交 Pull Request 前需阅读并同意贡献者许可协议 [CLA.md](CLA.md)（在 PR 描述中勾选 CLA 确认框，或在 PR 下评论 `I have read the CLA Document and I hereby sign the CLA`）。
