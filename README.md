# VPS Proxy Toolkit

English | [简体中文](README_CN.md)

[![Release](https://img.shields.io/github/v/release/Aaron-Lzb/vps-proxy-toolkit)](https://github.com/Aaron-Lzb/vps-proxy-toolkit/releases)
[![License](https://img.shields.io/github/license/Aaron-Lzb/vps-proxy-toolkit)](LICENSE)
[![Validation](https://github.com/Aaron-Lzb/vps-proxy-toolkit/actions/workflows/validate.yml/badge.svg)](https://github.com/Aaron-Lzb/vps-proxy-toolkit/actions/workflows/validate.yml)

A self-hosted VPS proxy toolkit for domain-based and domain-free Hysteria2 deployments, Xray diagnostics, TLS maintenance, and optional vnStat traffic monitoring.

Xray diagnostics support existing deployments; this project does not install Xray.

Deploy Hysteria2 on a VPS and connect using any compatible Hysteria2 client. Shadowrocket remains a documented client example, but the server deployment is not tied to one client application.

## Contents

- [Status](#status)
- [Deployment modes](#deployment-modes)
- [Features](#features)
- [Architecture](#architecture)
- [Supported VPS providers](#supported-vps-providers)
- [Beginner guide](#beginner-guide)
- [Requirements](#requirements)
- [Quick start](#quick-start)
- [Client configuration](#client-configuration)
- [Server configuration](#server-configuration)
- [Certificate renewal](#certificate-renewal)
- [Health checks](#health-checks)
- [Maintenance tool updates](#maintenance-tool-updates)
- [Documentation](#documentation)
- [Security](#security)

## Status

Development version: **v2.0.0** (pending acceptance). Latest published release: [v1.6.0](https://github.com/Aaron-Lzb/vps-proxy-toolkit/releases/tag/v1.6.0). See the [v2.0.0 draft notes and acceptance checklist](docs/release-v2.0.0.md).

**v1.4.0 - Global Maintenance Command** installs the read-only status helper as `hysteria-check`, so routine checks work from any directory. The command normally detects the VPS public IPv4 automatically and retains an optional manual form.

v1.5.0 adds unified, read-only Hysteria2 and Xray diagnostics with `sudo vpn-check`, including listener ownership, system resources, routing and private log summaries. See [VPN maintenance and Xray](docs/vpn-maintenance.md) for support boundaries and upgrading existing installations.

## Deployment modes

| Mode | Hysteria2 endpoint | Certificate verification | Reference |
| --- | --- | --- | --- |
| A · [Domain-based](docs/beginner-guide.md) | Domain with an A record, UDP 443 | Public CA and matching TLS name. Certbot renews Let's Encrypt certificates using TCP 80 for HTTP-01. | AWS Tokyo |
| B · [Domain-free](docs/domain-free-deployment.md) | Stable public IPv4, UDP 443 | Self-signed ECDSA P-256 leaf pinned by SHA-256. Rotate the certificate and client pins together. | OCI Osaka |

Both modes use Ubuntu, systemd and password-based Hysteria2 authentication. An independently installed Xray VLESS + REALITY service can run on TCP 443 in either mode. Select Mode A for broad client compatibility or Mode B if every client enforces the pin.

## Features

- Self-hosted Hysteria2 proxy server on an Ubuntu VPS
- QUIC transport over UDP 443 with TLS
- systemd startup and failure recovery
- Certbot renewal with a deploy hook, or a self-signed certificate with client pinning
- Unified, read-only `vpn-check` diagnostics for Hysteria2 and optional Xray, with interface traffic totals when vnStat is available
- Global `hysteria-update` command for safely updating project maintenance tools
- Provider-neutral server configuration
- Client-neutral connection model
- Maintained Shadowrocket split-routing example
- English and Simplified Chinese documentation

## Architecture

```text
Compatible Hysteria2 client
          |
          v
 Hysteria2 encrypted proxy
    QUIC + UDP 443
          |
          v
      YOUR_DOMAIN
          |
          v
     Ubuntu VPS
          |
          v
       Internet
```

The VPS supplies Ubuntu, a public IPv4 address, firewall controls, and UDP 443 connectivity. Hysteria2 provides authentication and encrypted proxy transport. The client supplies connection details and, where supported, routing and DNS policy.

See the [architecture guide](docs/architecture.md) for component boundaries and traffic flow.

## Supported VPS providers

The server framework may be deployed on:

- AWS EC2
- Oracle Cloud
- Google Cloud
- Azure
- DigitalOcean
- Vultr
- Other Linux VPS providers

Provider product names, firewall interfaces, and static-IP features differ. The [AWS deployment guide](docs/aws-deployment.md) remains the original tested reference; translate its network requirements to the selected provider.

## Beginner guide

New to VPS hosting, domains, DNS, or SSH? Follow the [step-by-step beginner guide](docs/beginner-guide.md), from choosing a server and buying a domain to connecting a client on your platform. No prior Linux experience or Apple device is required.

## Requirements

The requirements and quick start below cover Mode A. Follow the [domain-free guide](docs/domain-free-deployment.md) for Mode B.

Before deployment, prepare:

- An Ubuntu 22.04 or 24.04 VPS with a public IPv4 address
- Permission to allow inbound UDP 443 in the provider firewall
- A domain with a DNS A record pointing to the VPS public IPv4
- A client version that explicitly supports Hysteria2
- SSH access; the beginner guide explains your first login and terminal commands

A stable public IPv4 is recommended so a VPS restart or address reassignment does not leave the domain pointing to an outdated address.

Verify that the domain resolves to the VPS public IPv4 before requesting a certificate or installing the service.

Prefer allowing SSH access only from your trusted public IPv4 addresses.

Keep TCP 80 reachable for Certbot HTTP-01 issuance and renewal. Hysteria2 listens on UDP 443.

## Quick start

### 1. Prepare the VPS

Create an Ubuntu VPS, assign a stable public IPv4 when available, allow inbound UDP 443 and TCP 80 when using Certbot HTTP-01 validation, and point `YOUR_DOMAIN` to the server. AWS users can follow the [reference AWS deployment guide](docs/aws-deployment.md).

```bash
dig YOUR_DOMAIN
```

The returned IP should match the VPS public IPv4.

If the IP does not match, check the DNS A record and wait for DNS propagation.

### 2. Install Hysteria2

Run the installer as root from a trusted checkout:

```bash
sudo bash scripts/install-hysteria.sh
```

The installer preserves existing Hysteria2 configuration and systemd unit files. It also installs standalone `/usr/local/bin/hysteria-check` and `/usr/local/bin/hysteria-update`, plus the `vpn-check` alias, without requiring the repository checkout afterward. Review the printed next steps before starting the service.

### 3. Configure the server

Copy and edit the server example:

```text
configs/hysteria/config.example.yaml
```

Replace the applicable placeholders only in the private deployment copy:

```text
YOUR_DOMAIN
YOUR_PASSWORD
```

Never commit the completed configuration.

### 4. Enable the service

After installing the certificate and reviewing `/etc/hysteria/config.yaml`:

```bash
sudo systemctl enable --now hysteria-server
sudo systemctl status hysteria-server
```

Before continuing, confirm that the service status shows active (running).

After the first deployment, run `sudo vpn-check` before configuring a client to confirm the service and listener state.

### 5. Configure a client

In a compatible Hysteria2 client, configure the server domain, UDP port `443`, password, and TLS/SNI name. The password and domain must match the server.

Client interfaces and configuration syntax vary. Follow the documentation for the installed client version. This repository currently includes a detailed [Shadowrocket guide](docs/clients/shadowrocket.md) and split-routing example.

For the first connection, verify the node works in global proxy mode before adding complex routing rules.

## Client configuration

The Hysteria2 server is client-neutral. A client is suitable when its current version implements Hysteria2 and supports the connection fields used by this deployment: server domain, UDP port, password authentication, and TLS/SNI verification.

| Platform | Client examples |
| --- | --- |
| iOS / iPadOS | Hiddify, Shadowrocket |
| macOS | Hiddify, FlClash |
| Android | Hiddify, FlClash |
| Windows | Hiddify, FlClash |
| Linux | Hiddify, FlClash, or the official Hysteria CLI |

See the [beginner guide's client steps](docs/beginner-guide.md#12-choose-and-configure-a-client) for official sources, downloads, connection fields, and testing. Any compatible Hysteria2 client can connect regardless of OS or brand. FlClash uses ClashMeta; follow the bundled core's configuration requirements. Shadowrocket remains one maintained configuration example.

### Shadowrocket

The existing Shadowrocket example remains supported and intentionally client-specific:

```text
configs/shadowrocket/Hysteria2-Split-Routing.conf
```

It sends LAN and mainland China traffic directly and sends remaining traffic through the selected Hysteria2 proxy. See [Shadowrocket client configuration](docs/clients/shadowrocket.md) for node fields, routing flow, DNS design, and troubleshooting.

### Mihomo / Clash.Meta-compatible clients

Mihomo documents a native `hysteria2` proxy type. Configuration details can change with the core and client version, so this project links to the [official Mihomo Hysteria2 reference](https://wiki.metacubex.one/en/config/proxies/hysteria2/) instead of maintaining an unverified copy.

## Server configuration

The server example listens on UDP 443, reads Let's Encrypt certificates from `/etc/letsencrypt/live/YOUR_DOMAIN/`, and authenticates with `YOUR_PASSWORD`.

- `YOUR_PASSWORD`: Must exactly match the client password; never commit the real password to GitHub.

The default deployment uses Hysteria2 over standard QUIC/TLS on UDP 443 and configures HTTP masquerading to provide a normal web response for non-Hysteria2 HTTP requests. Additional protocol obfuscation such as Salamander is not enabled by default and should be considered only when required by the network environment.

The established server paths remain unchanged:

```text
/usr/local/bin/hysteria
/etc/hysteria/config.yaml
/etc/systemd/system/hysteria-server.service
```

Changing client software does not require changing these server paths.

## Certificate renewal

For Mode A, install the Certbot deploy hook so Hysteria2 loads each renewed certificate.

Certificate renewal is handled automatically by the Certbot timer, so manually running `certbot renew` is normally unnecessary.

```bash
sudo install -m 0755 scripts/restart-hysteria-after-renew.sh \
  /etc/letsencrypt/renewal-hooks/deploy/restart-hysteria-after-renew.sh
sudo certbot renew --dry-run
```

```text
Certbot renewal
       |
       v
renewal deploy hook
       |
       v
restart Hysteria2
       |
       v
load new certificate
```

## Health checks

v1.6.0 optionally reports today's and this month's interface RX/TX using vnStat. It measures all traffic on the default IPv4 interface, not individual proxy usage or AWS billing. On Ubuntu, optionally install it with `sudo apt update && sudo apt install vnstat`; see [maintenance](docs/vpn-maintenance.md) for service and query commands.

`vpn-check` and `hysteria-check` run the same read-only script and receive the same updates through `hysteria-update`. Xray is optional; an absent Xray service is informational. A stopped Hysteria2 service or a stopped, installed Xray service is critical. Local listeners do not prove external connectivity. REALITY is not checked as an ordinary local TLS certificate.

For routine checks on the VPS, run the following command to include protected certificate, listener and journal details. You can also run `vpn-check` without root.

```bash
sudo vpn-check
```

If the key checks pass, no further action is normally required. Run it again after system updates or a reboot to confirm that the service and listener are operating normally.

The public IPv4 is normally detected automatically through short, read-only HTTPS requests. If detection is unavailable, provide the address explicitly:

```bash
hysteria-check <PUBLIC_IP>
```

The helper rejects private and special-use IPv4 addresses. Passing a domain instead checks whether DNS returns a record. The check also reports TLS certificate lifetime, reboot requirements and disk usage. A standard Certbot path triggers a timer check, and self-signed certificates show the SHA-256 fingerprint. With sufficient permissions it also inspects global SSH authentication settings. Security update findings use existing local APT metadata.

For repository development or an existing deployment that has not rerun the installer, the original entry point remains supported:

```bash
bash scripts/check-status.sh <PUBLIC_IP>
```

When run in an interactive terminal, status labels are color-coded for quicker scanning: `PASS` is green, `INFO` is cyan, `WARN` is yellow, and `CRITICAL` is red. Colors are automatically disabled for non-TTY output, `TERM=dumb`, or when `NO_COLOR` is set, so pipes, redirects, CI logs, and automation continue to receive plain text.

`HEALTHY` exits with status 0; `ATTENTION REQUIRED` and `CRITICAL` exit with status 1. UDP 443 listening confirms only that the server appears to be listening locally. It does not prove full client-to-server connectivity or validate cloud-firewall rules.

## Maintenance tool updates

Update the project-provided maintenance tools from any directory:

```bash
sudo hysteria-update
```

The updater maintains `/usr/local/bin/hysteria-check` and ensures `/usr/local/bin/vpn-check` links to it. It downloads `scripts/check-status.sh` from the official `Aaron-Lzb/vps-proxy-toolkit` repository into a temporary file, validates the Bash shebang and syntax, and replaces the installed command only after validation succeeds. The repository checkout does not need to remain on the VPS.

The updater follows the repository `main` branch. It may install maintenance changes ahead of the latest release. For local v2.0.0 acceptance, install the checker directly from the candidate checkout using the maintenance guide. This does not update the installed Hysteria2 server binary or change the project `VERSION`.

Existing installations with an older updater should install the current `scripts/update-tools.sh` once from a trusted checkout, using the commands in the [maintenance guide](docs/vpn-maintenance.md#upgrade-maintenance-tools-only). Updating only the check script does not update the updater itself.
An existing checkout may still use its previous directory name; changing that local directory name is not required.

`hysteria-update` is **not a Hysteria2 server updater**. It does not update the Hysteria2 binary, modify `/etc/hysteria/config.yaml`, restart services, change firewall rules or certificates, renew certificates, or run `apt update` or `apt upgrade`. If download or validation fails, the existing `hysteria-check` installation remains unchanged.

## Documentation

English documentation:

- [Domain-based beginner guide](docs/beginner-guide.md)
- [Domain-free deployment](docs/domain-free-deployment.md)
- [VPN maintenance and upgrade](docs/vpn-maintenance.md)
- [System architecture](docs/architecture.md)
- [AWS reference VPS deployment](docs/aws-deployment.md)
- [Troubleshooting, deployment, and security checklists](docs/troubleshooting.md)
- [Shadowrocket client configuration](docs/clients/shadowrocket.md)

Simplified Chinese documentation:

- [中文项目主页](README_CN.md)
- [域名部署新手指南](docs/zh-CN/beginner-guide.md)
- [无域名部署](docs/zh-CN/domain-free-deployment.md)
- [VPN 维护和升级](docs/zh-CN/vpn-maintenance.md)
- [系统架构](docs/zh-CN/architecture.md)
- [VPS 部署指南](docs/zh-CN/vps-deployment.md)
- [故障排查指南](docs/zh-CN/troubleshooting.md)
- [Shadowrocket 客户端配置](docs/zh-CN/clients/shadowrocket.md)

Configuration references:

- [Hysteria2 server example](configs/hysteria/config.example.yaml)
- [Domain-free Hysteria2 server example](configs/hysteria/config.domain-free.example.yaml)
- [systemd service example](configs/systemd/hysteria-server.service)
- [Shadowrocket split-routing example](configs/shadowrocket/Hysteria2-Split-Routing.conf)

## Security

- Never upload private keys, certificates, real passwords, provider credentials, personal domains, or server IP addresses.
- Keep `YOUR_DOMAIN`, `YOUR_PASSWORD`, `YOUR_EMAIL`, and `YOUR_SERVER_IP` in public examples.
- Restrict SSH access and enable MFA on the VPS-provider account.
- Review provider firewall rules and installed scripts before use.
- Keep Ubuntu, Hysteria2, Certbot, and the selected client updated.

For diagnosis, use the [troubleshooting guide](docs/troubleshooting.md) and check DNS (Mode A), network firewalls, UDP 443, the service, TLS, authentication, and client configuration in order.

If you are new to self-hosting, start with the [beginner guide](docs/beginner-guide.md) before deploying, and test the node with a single client before adding more devices.

## License

See [LICENSE](LICENSE).
