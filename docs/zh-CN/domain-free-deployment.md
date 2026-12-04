# 无域名部署 Hysteria2

[English](../domain-free-deployment.md) | 简体中文

有稳定公网 IPv4 且所有客户端都支持证书指纹校验时，可选择此模式。OCI Osaka 是参考部署，AWS 和其他服务商也可使用。同一节点如果需要支持只接受公开 CA 证书的客户端，请选[域名部署](beginner-guide.md)。

## 1. 准备 VPS

使用 Ubuntu 22.04 或 24.04，在云防火墙和主机防火墙放行入站 UDP 443。SSH 使用公钥认证，关闭密码和键盘交互认证，只允许可信来源访问。操作见[新手指南的 SSH 步骤](beginner-guide.md)。此模式不需要 DNS A 记录或 TCP 80。若已单独部署监听 TCP 443 的 Xray，按需在两层防火墙放行该端口。本项目安装器只部署 Hysteria2。

## 2. 安装 Hysteria2 并生成证书

在全新 VPS 上进入可信的仓库副本，执行：

```bash
sudo bash scripts/install-hysteria.sh --domain-free
sudo bash scripts/generate-pinned-cert.sh /etc/hysteria/tls-pinned
```

安装器准备服务及维护命令，无域名模式跳过 Certbot 软件包。生成的 ECDSA P-256 证书有效期为 365 天，TLS 名称为 `proxy.invalid`，仅用于 SNI，无需解析。脚本创建私有目录，只输出证书指纹，并拒绝覆盖现有目录。私钥留在服务器上。

## 3. 配置并启动 Hysteria2

先查看[配置示例](../../configs/hysteria/config.domain-free.example.yaml)。已有部署应先备份配置并检查差异。全新部署可用项目示例替换上游样例，在 VPS 上编辑，并限制文件访问：

```bash
sudo install -m 0600 configs/hysteria/config.domain-free.example.yaml /etc/hysteria/config.yaml
sudoedit /etc/hysteria/config.yaml
```

把 `YOUR_USERNAME` 和 `YOUR_PASSWORD` 替换为私有用户名和强密码，保留证书路径及 UDP 端口。检查后执行：

```bash
sudo systemctl enable --now hysteria-server
sudo vpn-check
```

预期 Hysteria2 正在运行，本机监听 UDP 443，巡检识别自签名证书并显示 SHA-256 指纹。再用客户端验证外部连通性。

## 4. 配置客户端并验证指纹

通过可信 SSH 会话取得叶证书指纹。可核对 `sudo vpn-check` 输出，或执行：

```bash
sudo openssl x509 -in /etc/hysteria/tls-pinned/cert.pem -noout -fingerprint -sha256
```

[官方 Hysteria2 客户端](https://v2.hysteria.network/docs/getting-started/Client/)使用私有 YAML 文件：

```yaml
server: YOUR_SERVER_IP:443
auth: 'YOUR_USERNAME:YOUR_PASSWORD'
tls:
  sni: proxy.invalid
  insecure: true
  pinSHA256: 'YOUR_CERT_SHA256'
socks5:
  listen: 127.0.0.1:1080
```

将 `YOUR_CERT_SHA256` 替换为去掉冒号及标签后的 64 位十六进制指纹。`insecure: true` 跳过公开 CA 验证，必须配合叶证书指纹。使用支持仅匹配叶证书的新版客户端（Hysteria2 从 [v2.6.4](https://v2.hysteria.network/docs/Changelog/#264) 起支持）。

Clash Verge Rev 可在私有 Mihomo 配置的 `proxies` 下增加节点，并把它加入要使用的代理组：

```yaml
- name: Pinned Hysteria2
  type: hysteria2
  server: YOUR_SERVER_IP
  port: 443
  password: 'YOUR_USERNAME:YOUR_PASSWORD'
  sni: proxy.invalid
  skip-cert-verify: true
  fingerprint: 'YOUR_CERT_SHA256'
  udp: true
```

`fingerprint` 填入 64 位十六进制指纹，与 `client-fingerprint` 设置不同。详见 [Mihomo 文档](https://wiki.metacubex.one/en/config/proxies/hysteria2/)。本地已测试 Clash Verge Rev 2.5.10 自带的 Mihomo v1.19.33 内核对正确和错误指纹的处理。

[Shadowrocket](clients/shadowrocket.md) 可参考 [Hysteria2 URI 规范](https://v2.hysteria.network/docs/developers/URI-Scheme/)中的 `sni`、`insecure` 和 `pinSHA256`。仅在确认当前版本会强制校验时使用本模式。先用正确指纹连接，再在测试副本中改错一位并确认连接失败，最后恢复。此次整合尚未在 Shadowrocket 真机确认此行为。如果无法确认，请使用已验证的客户端或域名部署。节点链接和配置均须按凭据保管。

## 5. 维护证书

运行 `sudo vpn-check` 检查到期时间及磁盘证书指纹。证书到期前，将生成器指向**新**目录，例如 `/etc/hysteria/tls-pinned-next`。通过 SSH 记录新指纹，在计划维护窗口更新两个 TLS 路径并重启 Hysteria2。所有客户端同步更新指纹并验证重连。新证书验证通过前，妥善保留旧配置、证书及私钥以便回滚。服务端换证后，旧指纹即不再匹配。

Xray VLESS + XTLS-Vision + REALITY 可独立使用 TCP 443，连接已有的 Vision 部署时，填写服务器公网 IPv4、TCP 443、分配的 UUID、`xtls-rprx-vision` 流控，以及与服务端匹配的 REALITY 服务器名称、公钥和 short ID。两个服务的凭据分别保管。已有服务的诊断方法见[维护指南](vpn-maintenance.md)。
