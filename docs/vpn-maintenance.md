# VPN maintenance and Xray

English | [简体中文](zh-CN/vpn-maintenance.md)

`sudo vpn-check` covers both deployment modes. A `tls.cert` path under `/etc/letsencrypt/live/` triggers the Certbot timer check. A verified self-signed certificate elsewhere reports its SHA-256 fingerprint and skips Certbot. For other custom certificate paths, verify renewal separately. Domain-free setups use the public IPv4 directly. See the [domain-free guide](domain-free-deployment.md) for rotation. SSH checks read global authentication settings. Verify actual login and `Match` rules separately.

## Optional interface traffic statistics

Install with `sudo apt update && sudo apt install vnstat`, then run `sudo systemctl enable --now vnstat`. The shared check uses vnStat 2.x's `--oneline` output for the default IPv4 interface. Missing vnStat is informational; an inactive service, unavailable interface or unsupported output is a warning. A newly initialized database may have no history yet. Statistics start after collection begins and measure total interface traffic, not Hysteria2/Xray separately or AWS billing. For manual queries, use `vnstat -i YOUR_INTERFACE -l` (Ctrl+C to stop), `vnstat -i YOUR_INTERFACE -d` (daily), and `vnstat -i YOUR_INTERFACE -m` (monthly).

Hysteria2 uses UDP 443; an independently installed Xray VLESS + REALITY service uses TCP 443. They can coexist because TCP and UDP are separate transports. This project installs Hysteria2, not Xray. Xray installation, credentials and client setup remain the operator's responsibility.

The checker recognizes standard `hysteria-server.service` and `xray.service`, and legacy `oci-proxy-hysteria.service` and `oci-proxy-xray.service`. It uses systemd and the running process arguments. Aliases with a common systemd unit ID count once. Multiple distinct units or ambiguous config arguments produce a warning. Listener ownership is checked against the main service PID. Supported layouts use a recognized executable and one absolute config path. The legacy Hysteria2 `.yaml` file contains JSON, parsed with Ubuntu's Python 3. Raw config and log contents stay private.

## Upgrade maintenance tools only

For either layout, run the migration on one server at a time from a trusted checkout of the intended release:

```bash
sudo bash scripts/migrate-maintenance.sh
sudo vpn-check
sudo hysteria-check
```

The script replaces three maintenance commands in `/usr/local/bin/`. It recognizes the standard `vpn-check` symlink and legacy OCI standalone checker, and stops on unfamiliar files or links. The first snapshot is kept in `/usr/local/bin/.vps-proxy-toolkit-backup/` across repeat runs. Roll back from the same checkout to restore the original files and links and remove commands that were originally absent:

```bash
sudo bash scripts/migrate-maintenance.sh --rollback
```

`sudo hysteria-update` downloads the shared checker from the toolkit's GitHub `main`. After a rollback, keep the restored version until you are ready to update again. `hysteria-check [PUBLIC_IP]` and repository invocation still work. Use `vpn-check <PUBLIC_IP>` if automatic detection fails.

## Migration verification checklist

- [ ] On the standard layout, record both service PIDs, config-check summaries and listeners before migration. Verify Certbot reporting and compare the service state afterward.
- [ ] On the legacy OCI layout, confirm the old unit names, PIDs, TLS fingerprint and vnStat readings. Confirm absent Certbot does not cause a warning.
- [ ] Compare `/proc/meminfo`, `df -P /` and vnStat's daily and monthly totals on the default IPv4 interface. Record the overall status and exit code.
- [ ] Repeat the migration and confirm the first backup is intact. Roll back once and verify the restored files, symlinks and absent commands. Confirm proxy configuration and PIDs are unchanged throughout.
- [ ] Verify the updater source and downloaded contents when exercising routine updates. The [v2.1.0 record](release-v2.1.0.md) documents the Tokyo and Osaka migration acceptance.

## Severity and scope

`PASS` means a check succeeded, `INFO` reports optional or informational findings, `WARN` flags an issue or an unreliable check, and `CRITICAL` reports a confirmed fault. Overall uses the highest severity. Healthy exits 0, warning or critical exits 1. Colors follow TTY, `NO_COLOR` and `TERM=dumb`. RAM uses `MemAvailable` and warns at 90%. Swap use is informational. Root disk use comes from `df -P /` and warns at 80% and becomes critical at 90%. Traffic uses the current day and month in server-local time. SSH checks global authentication settings. The firewall summary identifies known active managers and leaves rule and public reachability verification to separate checks.

The Xray check uses `run -dump` to parse and merge the file with all output discarded. The previous `run -test` constructs the server and can initialize file logging. Journal summaries count available error-level entries in the last 24 hours. Security update counts use entries containing `-security` in cached upgradable package metadata.

Keep private credentials outside Git. VLESS + REALITY deployments use a client UUID, a server private key and matching client public key, server name and short ID. Use placeholders such as `YOUR_UUID`, `YOUR_REALITY_PRIVATE_KEY`, `YOUR_REALITY_PUBLIC_KEY`, `YOUR_SERVER_NAME` and `YOUR_SHORT_ID` in shared notes. Never copy the live configuration into this repository.
