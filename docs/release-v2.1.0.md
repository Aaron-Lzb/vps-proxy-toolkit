# v2.1.0 - Unified Maintenance for AWS and OCI

English | [简体中文](#简体中文)

## Highlights

- One read-only `vpn-check` and `hysteria-check` for the standard and legacy OCI layouts. The checker identifies running services and config paths and verifies socket ownership by PID.
- Certbot renewal diagnostics for standard Let's Encrypt paths, and expiry and SHA-256 fingerprint checks for self-signed certificates.
- Migration preserves the original maintenance commands for rollback. `hysteria-update` uses the toolkit's GitHub `main` as its source.
- Retains Hysteria2, Xray, and optional vnStat diagnostics and adds swap and host firewall manager summaries.

## Acceptance record

| Check | AWS Tokyo | OCI Osaka |
| --- | --- | --- |
| Layout and certificate | Standard units and Certbot timer detected | Legacy units and self-signed fingerprint detected |
| Both checker entry points | Healthy, exit 0 | Healthy, exit 0 |
| Migration, repeat run, rollback, and reinstall | Passed, original files and alias restored during rollback | Passed, original standalone checker and absent entries restored during rollback |
| Configuration, services and client traffic | Config digests, PIDs, process start identities and listeners matched. Mihomo Hysteria2 and VLESS connections succeeded before and after | Same checks passed on the legacy layout |

Both VPS installations retained identical accepted maintenance scripts. The live acceptance compared CPU, RAM, swap, disk, SSH settings, firewall managers, cached security updates, and vnStat with independent read-only queries. Routine remote updating was excluded from migration acceptance and is a separate release delivery check.

## 简体中文

### 发布要点

- `vpn-check` 和 `hysteria-check` 共用一套只读巡检，支持标准布局和 OCI 旧布局。按运行进程确定配置路径，并按 PID 核实监听归属。
- 检查标准 Let's Encrypt 路径的 Certbot 续期状态，以及自签名证书的有效期和 SHA-256 指纹。
- 迁移时保留旧维护命令以便回滚。日常更新由 `hysteria-update` 从主项目 GitHub `main` 获取脚本。
- 延续 Hysteria2、Xray 和可选 vnStat 诊断，并增加 Swap 和主机防火墙管理器摘要。

### 验收记录

| 检查 | AWS Tokyo | OCI Osaka |
| --- | --- | --- |
| 布局与证书 | 识别标准服务及 Certbot 定时器 | 识别旧服务和自签名证书指纹 |
| 两个巡检入口 | 健康，退出码 0 | 健康，退出码 0 |
| 迁移、重跑、回滚及重装 | 通过，回滚恢复原文件与链接 | 通过，回滚恢复原独立巡检及缺省状态 |
| 配置、服务与客户端 | 配置摘要、PID、进程启动标识及监听一致。Mihomo 的 Hysteria2、VLESS 在迁移前后均成功连接 | 同样在旧布局通过 |

两台 VPS 保留完全一致的已验收脚本。实机使用独立只读命令交叉核对了 CPU、RAM、Swap、磁盘、SSH 策略、防火墙管理器、缓存安全更新和 vnStat。常规远程更新不属于迁移验收，属于正式发布交付阶段的独立核验项。
