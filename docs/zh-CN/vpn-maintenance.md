# VPN 维护与 Xray

[English](../vpn-maintenance.md) | 简体中文

`sudo vpn-check` 适用于两种部署。若 `tls.cert` 位于标准 `/etc/letsencrypt/live/` 路径，脚本检查 Certbot 定时器。其他路径的证书若确认为自签名，会显示 SHA-256 指纹，跳过 Certbot。自定义路径下的其他证书应单独确认续期方式。无域名模式直接使用公网 IPv4，换证见[无域名指南](domain-free-deployment.md)。SSH 检查读取全局认证设置，实际登录与 `Match` 条件需独立验证。

## 可选网卡流量统计

使用 `sudo apt update && sudo apt install vnstat` 安装，再运行 `sudo systemctl enable --now vnstat`。共享巡检脚本通过 vnStat 2.x 的 `--oneline` 查询默认 IPv4 网卡。未安装仅提示信息；服务未运行、无法确定网卡或输出格式不受支持时会警告。新建数据库可能暂时没有历史数据。统计从开始采集后生效，包含网卡全部流量，不区分 Hysteria2/Xray，也不等同于 AWS 计费。手动查询可用 `vnstat -i YOUR_INTERFACE -l`（Ctrl+C 退出）、`vnstat -i YOUR_INTERFACE -d`（每日）和 `vnstat -i YOUR_INTERFACE -m`（每月）。

Hysteria2 使用 UDP 443；独立安装的 Xray VLESS + REALITY 使用 TCP 443。TCP 与 UDP 是不同传输协议，因此可以共存。本项目安装 Hysteria2，不提供 Xray 安装；Xray 安装、凭据与客户端配置仍由部署者负责。

巡检支持 `hysteria-server.service`、`/usr/local/bin/hysteria`、`/etc/hysteria/config.yaml`，以及 `xray.service`、`/usr/local/bin/xray`、`/usr/local/etc/xray/config.json`。自定义 Xray 路径需要适配；标准文件验证通过不代表自定义服务正在使用它。REALITY 不使用 Hysteria2 的 Let's Encrypt 证书。

## 仅升级维护工具

现有域名部署可以保留服务端配置、Certbot 钩子和客户端。只升级工具时，从目标版本的可信仓库副本运行以下命令。验收时使用本地候选版本，回滚时在上一个可信版本的副本中重复相同步骤。

```bash
sudo install -m 0755 scripts/check-status.sh /usr/local/bin/hysteria-check
sudo install -m 0755 scripts/update-tools.sh /usr/local/bin/hysteria-update
sudo ln -sfn hysteria-check /usr/local/bin/vpn-check
sudo vpn-check
```

日常可用 `sudo hysteria-update` 更新共享脚本并确保别名存在。更新源是 GitHub `main`。本地候选版本或回滚验收期间，保留手动安装的脚本，避免更新器将其替换为远程版本。之后可以删除仓库副本。`hysteria-check [PUBLIC_IP]` 和仓库调用继续兼容；自动检测失败时使用 `vpn-check <PUBLIC_IP>`。

所有诊断均只读，包括 Xray `run -test`。不输出配置或日志原文。日志摘要统计最近 24 小时内可用的错误级别记录；历史保留不足不能证明期间没有错误。CPU 负载和运行时间仅供参考；内存达到 90% 警告，磁盘达到 80% 警告、90% 严重。证书文件不可读或无法查看监听进程归属时会警告。缺少本地 APT 元数据时仅提示信息。安全更新检查统计本地可升级软件包列表中含 `-security` 的条目。退出码 0 表示没有警告或严重问题，1 表示需要关注。颜色遵循 TTY、`NO_COLOR` 和 `TERM=dumb` 规则。

凭据须保留在 Git 之外。VLESS + REALITY 使用客户端 UUID、服务端私钥以及匹配的客户端公钥、服务器名称和 short ID。共享说明只能使用 `YOUR_UUID`、`YOUR_REALITY_PRIVATE_KEY`、`YOUR_REALITY_PUBLIC_KEY`、`YOUR_SERVER_NAME`、`YOUR_SHORT_ID` 等占位符，切勿复制真实配置到仓库。
