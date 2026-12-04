# v2.0.0 - Domain-Based & Domain-Free Deployment

English | [简体中文](#简体中文)

## Draft release notes

- Mode A keeps domain-based Hysteria2 deployment with Let's Encrypt and Certbot. AWS Tokyo is the reference.
- Mode B adds Hysteria2 deployment to a stable public IPv4 with no personal domain. Clients pin the SHA-256 fingerprint of a self-signed ECDSA P-256 leaf certificate. OCI Osaka is the reference.
- Both modes use Hysteria2 on UDP 443. The toolkit can diagnose an independently installed Xray VLESS + REALITY service on TCP 443. Optional vnStat reports network-interface totals.
- `vpn-check` and `hysteria-check` share read-only TLS and service diagnostics. Existing deployments can [upgrade the maintenance tools](vpn-maintenance.md#upgrade-maintenance-tools-only) without reinstalling the proxy. `hysteria-update` continues to follow GitHub `main`.

## Acceptance checklist

| Check | Status and evidence |
| --- | --- |
| Local checks | Passed. Bash syntax for each script, ShellCheck, YAML, repository tests and documentation checks. The macOS run skips the util-linux pseudo-TTY cases. |
| Local data path | Passed on loopback. The domain template connected with a local CA and matching TLS name. Hysteria2 v2.14.0 and Clash Verge Rev 2.5.10's Mihomo v1.19.33 accepted the correct leaf pin and rejected the wrong one. After local rotation, Hysteria2 rejected the old pin and reconnected with the new one. |
| Mocked installer and updater | Passed. Both installer modes selected the expected packages and preserved the existing config and service unit on repeat runs. The updater fixtures exercise validation, replacement, and preservation after failed downloads or invalid Bash. |
| Existing instances | Historical reference evidence only. AWS Tokyo has run the domain design and OCI Osaka has run the pinned design. This candidate still needs acceptance on disposable hosts. |
| Fresh instance and release CI | Pending. Run the steps below on the exact revision intended for release. |

No failing local checks are recorded. Complete the fresh-host checks and review the results before approving publication.

- [ ] **Mode A:** On a fresh Ubuntu VPS, follow the [domain guide](beginner-guide.md). Verify A record resolution, HTTP-01 issuance, client traffic over UDP 443, an active Certbot timer, and simulated renewal. If verifying the restart hook, test it separately on the disposable host, since the default Certbot dry run does not execute deploy hooks.
- [ ] **Mode B:** On a fresh Ubuntu VPS, follow the [domain-free guide](domain-free-deployment.md). Verify a pinned external connection without DNS or Certbot, confirm the wrong pin fails, and rotate the leaf. Verify the old pin fails and the new one reconnects. Confirm the checker reports the fingerprint of the configured certificate.
- [ ] **Upgrade and coexistence:** On a disposable host with a copy of the older deployment layout, install only the candidate maintenance tools and verify both entry points. Repeat the installation and confirm proxy configs and processes were preserved. Where Xray and vnStat are present, check that TCP 443 is diagnosed separately and interface totals match vnStat. Review any warnings before signing off.
- [ ] **Client support:** Use only clients that reject an incorrect pin. Shadowrocket Mode B device testing is pending. Keep it conditional in the documentation unless a specific build passes both pin tests.
- [ ] **Publish:** Confirm both fresh-host modes pass, the candidate passes Ubuntu GitHub Actions including pseudo-TTY checks, and the owner approves publication. Match the release tag, source revision and `VERSION`.

## 简体中文

### 发布说明草稿

- 模式 A 保留使用域名、Let's Encrypt 和 Certbot 的 Hysteria2 部署，以 AWS Tokyo 为参考。
- 模式 B 新增通过稳定公网 IPv4 部署 Hysteria2，无需个人域名。客户端固定 ECDSA P-256 自签名叶证书的 SHA-256 指纹，以 OCI Osaka 为参考。
- 两种模式均使用 UDP 443。巡检可诊断独立部署在 TCP 443 的 Xray VLESS + REALITY。可选的 vnStat 提供网卡总流量。
- `vpn-check` 与 `hysteria-check` 共用只读服务及证书诊断。已有部署可[仅升级维护工具](zh-CN/vpn-maintenance.md#仅升级维护工具)，无需重装代理。日常更新器 `hysteria-update` 继续跟随 GitHub `main`。

### 验收清单

| 项目 | 状态与证据 |
| --- | --- |
| 本地检查 | 通过。逐文件 Bash 语法、ShellCheck、YAML、仓库测试和文档检查。macOS 环境跳过了依赖 util-linux 的伪终端用例。 |
| 本地数据链路 | 回环测试通过。域名模板使用本地 CA 和匹配的 TLS 名称成功连接。Hysteria2 v2.14.0 和 Clash Verge Rev 2.5.10 自带的 Mihomo v1.19.33 均接受正确叶证书指纹并拒绝错误指纹。本地换证后，官方客户端拒绝旧指纹并使用新指纹重连。 |
| 模拟安装及更新 | 通过。两个安装入口选择了预期软件包，重复运行保留已有配置和服务单元。更新器用例覆盖验证、替换，以及下载失败或 Bash 无效时保留旧脚本。 |
| 已有实例 | 历史参考证据。AWS Tokyo 使用过域名方案，OCI Osaka 使用过指纹方案。当前候选版本仍需在可丢弃实例上验收。 |
| 全新实例与发布 CI | 待验证。按下列步骤测试计划发布的确切代码版本。 |

本地暂无失败项。完成全新实例验证并复核结果后再审批发布。

- [ ] **模式 A：** 在全新 Ubuntu VPS 上执行[域名指南](zh-CN/beginner-guide.md)，核对 A 记录、HTTP-01 签发、UDP 443 客户端流量、自动续期定时器及模拟续期。需验证重启钩子时，在测试实例单独验证，Certbot 默认模拟续期不执行 deploy hook。
- [ ] **模式 B：** 在全新 Ubuntu VPS 上执行[无域名指南](zh-CN/domain-free-deployment.md)。验证无 DNS 或 Certbot 时外部客户端仍可凭正确指纹连接，错误指纹被拒绝。更换叶证书后确认旧指纹失效、新指纹可重连，并核对巡检显示配置文件所用证书的指纹。
- [ ] **升级与共存：** 在还原旧版部署布局的测试实例上仅安装候选维护工具，验证两个巡检入口。重复安装并确认代理配置和进程均保留。如有 Xray 与 vnStat，核对 TCP 443 独立诊断及网卡流量。通过前复核所有警告。
- [ ] **客户端支持：** 仅使用会拒绝错误指纹的客户端。Shadowrocket 无域名模式仍待真机验证。在具体版本通过正确及错误指纹测试前，文档继续将其列为有条件支持。
- [ ] **正式发布：** 核对两种全新实例验收、候选提交的 Ubuntu GitHub Actions（含伪终端用例）及项目所有者批准。确认 Tag、源码提交和 `VERSION` 一致。
