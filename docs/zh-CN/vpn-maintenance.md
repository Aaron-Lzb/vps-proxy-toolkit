# VPN 维护与 Xray

[English](../vpn-maintenance.md) | 简体中文

`sudo vpn-check` 适用于两种部署。若 `tls.cert` 位于标准 `/etc/letsencrypt/live/` 路径，脚本检查 Certbot 定时器。其他路径的证书若确认为自签名，会显示 SHA-256 指纹，跳过 Certbot。自定义路径下的其他证书应单独确认续期方式。无域名模式直接使用公网 IPv4，换证见[无域名指南](domain-free-deployment.md)。SSH 检查读取全局认证设置，实际登录与 `Match` 条件需独立验证。

## 可选网卡流量统计

使用 `sudo apt update && sudo apt install vnstat` 安装，再运行 `sudo systemctl enable --now vnstat`。共享巡检脚本通过 vnStat 2.x 的 `--oneline` 查询默认 IPv4 网卡。未安装仅提示信息；服务未运行、无法确定网卡或输出格式不受支持时会警告。新建数据库可能暂时没有历史数据。统计从开始采集后生效，包含网卡全部流量，不区分 Hysteria2/Xray，也不等同于 AWS 计费。手动查询可用 `vnstat -i YOUR_INTERFACE -l`（Ctrl+C 退出）、`vnstat -i YOUR_INTERFACE -d`（每日）和 `vnstat -i YOUR_INTERFACE -m`（每月）。

Hysteria2 使用 UDP 443；独立安装的 Xray VLESS + REALITY 使用 TCP 443。TCP 与 UDP 是不同传输协议，因此可以共存。本项目安装 Hysteria2，不提供 Xray 安装；Xray 安装、凭据与客户端配置仍由部署者负责。

巡检按实际 systemd 服务和主进程参数识别标准的 `hysteria-server.service`、`xray.service`，以及旧版 `oci-proxy-hysteria.service`、`oci-proxy-xray.service`。同一服务的别名按 systemd 单元 ID 合并。发现两套独立单元或配置路径不明确时报告警告，跳过无法核实的项目。监听归属按主进程 PID 核对。支持标准二进制以及单一绝对配置路径，旧 OCI 的 Hysteria2 配置虽为 `.yaml`，其 JSON 内容使用 Ubuntu 的 Python 3 解析。配置和日志原文均不输出。

## 仅升级维护工具

两种布局均可按以下步骤迁移。每次操作一台服务器，在已核对发布版本的可信仓库副本中执行：

```bash
sudo bash scripts/migrate-maintenance.sh
sudo vpn-check
sudo hysteria-check
```

脚本只替换 `/usr/local/bin/` 下的三个维护命令。它识别标准的 `vpn-check` 链接和旧 OCI 独立巡检，遇到不识别的文件或链接会停止。首次备份保存在 `/usr/local/bin/.vps-proxy-toolkit-backup/`，重复执行不会覆盖备份。用同一份仓库副本回滚，可恢复原文件和链接，并移除原本不存在的入口：

```bash
sudo bash scripts/migrate-maintenance.sh --rollback
```

`sudo hysteria-update` 从主项目 GitHub `main` 下载共享巡检脚本。回滚后可保留已恢复的版本，待下次维护再更新。`hysteria-check [PUBLIC_IP]` 和仓库调用仍可用。自动检测失败时可运行 `vpn-check <PUBLIC_IP>`。

## 迁移核验清单

- [ ] 在标准布局主机记录两项服务的 PID、配置校验摘要和监听状态。迁移后验证 Certbot 分支并对比状态。
- [ ] 在旧 OCI 布局主机记录对应状态。迁移后核对旧服务名、PID、TLS 指纹和 vnStat，确认没有因缺少 Certbot 产生警告。
- [ ] 在两台主机比较 `/proc/meminfo`、`df -P /` 和默认 IPv4 网卡的 vnStat 日月统计。记录 Overall 和退出码。
- [ ] 重复迁移，确认首次备份未变。执行一次回滚并核对入口、链接及缺省状态。整个过程中确认代理配置和 PID 均未变化。
- [ ] 执行日常更新时核对更新源与下载内容。东京和大阪的迁移验收见 [v2.1.0 记录](../release-v2.1.0.md#简体中文)。

## 判定与限制

`PASS` 表示核对通过，`INFO` 为信息或可选项缺失，`WARN` 表示异常或无法可靠核实，`CRITICAL` 表示已确认的关键故障。Overall 取最高级别，健康返回 0，有警告或严重问题返回 1。颜色遵循 TTY、`NO_COLOR` 和 `TERM=dumb`。RAM 根据 `MemAvailable` 计算，90% 起警告。Swap 使用率仅供参考。根分区采用 `df -P /`，80% 起警告、90% 起严重。vnStat 只报告当前服务器日期和月份。SSH 只读检查全局认证策略，防火墙只报告可识别的主机管理工具状态。实际规则及外部连通需独立验证。

Xray 巡检使用 `run -dump` 解析并合并配置，丢弃全部输出。此前的 `run -test` 会构建服务对象，可能初始化文件日志。日志摘要只统计日志系统中可读的最近 24 小时错误级别条数。安全更新统计使用本地可升级软件包列表中含 `-security` 的条目。

凭据须保留在 Git 之外。VLESS + REALITY 使用客户端 UUID、服务端私钥以及匹配的客户端公钥、服务器名称和 short ID。共享说明只能使用 `YOUR_UUID`、`YOUR_REALITY_PRIVATE_KEY`、`YOUR_REALITY_PUBLIC_KEY`、`YOUR_SERVER_NAME`、`YOUR_SHORT_ID` 等占位符，切勿复制真实配置到仓库。
