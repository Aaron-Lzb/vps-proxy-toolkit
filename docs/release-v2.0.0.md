# v2.0.0 - Domain-Based & Domain-Free Deployment

English | [简体中文](#简体中文)

## Release notes

- Mode A keeps domain-based Hysteria2 deployment with Let's Encrypt and Certbot. AWS Tokyo is the reference.
- Mode B adds Hysteria2 deployment to a stable public IPv4 with no personal domain. Clients pin the SHA-256 fingerprint of a self-signed ECDSA P-256 leaf certificate. OCI Osaka is the reference.
- Both modes use Hysteria2 on UDP 443. The toolkit can diagnose an independently installed Xray VLESS + REALITY service on TCP 443. Optional vnStat reports network-interface totals.
- `vpn-check` and `hysteria-check` share read-only TLS and service diagnostics. Existing deployments can [upgrade the maintenance tools](vpn-maintenance.md#upgrade-maintenance-tools-only) without reinstalling the proxy. `hysteria-update` continues to follow GitHub `main`.

## Validation record

- [x] The project owner confirmed acceptance of the release and authorized publication.
- [x] Local Bash syntax, ShellCheck, YAML, and repository tests passed. The mocked installers retained existing configurations and units on repeat runs.
- [x] A local CA and matching TLS name worked with Mode A. Hysteria2 v2.14.0 and Mihomo v1.19.33 accepted the correct Mode B pin and rejected a wrong one. The official Hysteria2 client reconnected with the new pin after local certificate rotation and rejected the old pin.
- [x] Ubuntu GitHub Actions passed on the accepted implementation, including pseudo-TTY tests.

The AWS Tokyo and OCI Osaka deployments are historical references. No per-test logs were supplied for fresh VPS provisioning, live Certbot renewal, or an in-place upgrade on those instances. Shadowrocket leaf-pin enforcement remains unverified on-device. Use a client that demonstrably enforces the pin for Mode B.

## 简体中文

### 发布说明

- 模式 A 保留使用域名、Let's Encrypt 和 Certbot 的 Hysteria2 部署，以 AWS Tokyo 为参考。
- 模式 B 新增通过稳定公网 IPv4 部署 Hysteria2，无需个人域名。客户端固定 ECDSA P-256 自签名叶证书的 SHA-256 指纹，以 OCI Osaka 为参考。
- 两种模式均使用 UDP 443。巡检可诊断独立部署在 TCP 443 的 Xray VLESS + REALITY。可选的 vnStat 提供网卡总流量。
- `vpn-check` 与 `hysteria-check` 共用只读服务及证书诊断。已有部署可[仅升级维护工具](zh-CN/vpn-maintenance.md#仅升级维护工具)，无需重装代理。日常更新器 `hysteria-update` 继续跟随 GitHub `main`。

### 验收记录

- [x] 项目所有者确认版本验收通过并授权正式发布。
- [x] 本地 Bash 语法、ShellCheck、YAML 和仓库测试通过。模拟安装重复执行时保留了已有配置和服务单元。
- [x] 模式 A 使用本地 CA 和匹配的 TLS 名称成功连接。模式 B 使用 Hysteria2 v2.14.0 和 Mihomo v1.19.33 接受正确指纹、拒绝错误指纹。官方 Hysteria2 客户端在本地换证后拒绝旧指纹，并使用新指纹成功重连。
- [x] 已验收的实现通过 Ubuntu GitHub Actions，包括伪终端测试。

AWS Tokyo 与 OCI Osaka 为历史参考部署。全新 VPS 安装、真实 Certbot 续期及现有实例原地升级没有逐项日志可核对。Shadowrocket 的叶证书指纹校验仍未在真机验证。模式 B 需使用已确认会强制校验指纹的客户端。
