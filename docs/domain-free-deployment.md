# Domain-free Hysteria2 deployment

English | [简体中文](zh-CN/domain-free-deployment.md)

Use this mode if you have a stable public IPv4 and can pin a certificate on every client. OCI Osaka is the reference for this mode. AWS and other providers can use the same setup. For clients that rely on public CA validation, use the [domain-based guide](beginner-guide.md).

## 1. Prepare the VPS

Use Ubuntu 22.04 or 24.04 and allow inbound UDP 443 in the cloud and host firewalls. Use SSH public-key authentication, disable password and keyboard-interactive login, and restrict SSH to trusted sources. See the [SSH setup in the beginner guide](beginner-guide.md). This mode needs no DNS A record or TCP 80. If you separately run Xray on TCP 443, allow that port in both firewalls as needed. The installer here deploys Hysteria2 only.

## 2. Install Hysteria2 and generate a certificate

On a new VPS, run the following from a trusted checkout. The installer prepares the service and maintenance commands and skips the Certbot package in this mode.

```bash
sudo bash scripts/install-hysteria.sh --domain-free
sudo bash scripts/generate-pinned-cert.sh /etc/hysteria/tls-pinned
```

The certificate uses ECDSA P-256, is valid for 365 days and has the TLS name `proxy.invalid`. That name is used only for SNI and does not need to resolve. The helper creates a private directory, prints only the certificate fingerprint and refuses to overwrite an existing directory. Keep the private key on the server.

## 3. Configure and start Hysteria2

Review [the example](../configs/hysteria/config.domain-free.example.yaml). If a deployment is already configured, back it up and review changes before replacing it. For a fresh deployment, replace the upstream sample with the project example, edit it locally on the VPS, and restrict access to the file:

```bash
sudo install -m 0600 configs/hysteria/config.domain-free.example.yaml /etc/hysteria/config.yaml
sudoedit /etc/hysteria/config.yaml
```

Replace `YOUR_USERNAME` and `YOUR_PASSWORD` with a private username and strong password. Keep the certificate paths and UDP port. After review:

```bash
sudo systemctl enable --now hysteria-server
sudo vpn-check
```

Expect Hysteria2 to be active, a local UDP 443 listener, and self-signed certificate details with a SHA-256 fingerprint. Test external connectivity from a client.

## 4. Configure a client and verify the pin

Obtain the leaf certificate's fingerprint over your trusted SSH session. Compare against `sudo vpn-check`, or run:

```bash
sudo openssl x509 -in /etc/hysteria/tls-pinned/cert.pem -noout -fingerprint -sha256
```

For the [official Hysteria2 client](https://v2.hysteria.network/docs/getting-started/Client/), use a private YAML file:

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

Replace `YOUR_CERT_SHA256` with the 64 hex digits of the fingerprint, omitting the colons and the label. `insecure: true` bypasses public CA verification and must be paired with the leaf pin. Use a current Hysteria2 client with leaf-only pinning (introduced in [v2.6.4](https://v2.hysteria.network/docs/Changelog/#264)).

For Clash Verge Rev, add this entry under `proxies` in a private Mihomo profile and include it in the proxy group you use:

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

Use the 64 hex digits in `fingerprint`; `client-fingerprint` is a different setting. See the [Mihomo reference](https://wiki.metacubex.one/en/config/proxies/hysteria2/). Clash Verge Rev 2.5.10's bundled Mihomo v1.19.33 was checked locally with both a matching and a mismatched pin.

For [Shadowrocket](clients/shadowrocket.md), the [Hysteria2 URI specification](https://v2.hysteria.network/docs/developers/URI-Scheme/) defines `sni`, `insecure` and `pinSHA256`. Only use domain-free mode on a build that demonstrably enforces the pin. Connect with the correct pin, then change one digit in a test copy and confirm that the connection fails. Restore the correct pin. Shadowrocket enforcement has not been verified on a device for this integration. If you cannot confirm it, use a verified client or the domain-based deployment. Treat all node links and profiles as credentials.

## 5. Maintain the certificate

Use `sudo vpn-check` to review expiry and the on-disk fingerprint. Before expiry, run the generator with a **new** directory, such as `/etc/hysteria/tls-pinned-next`. Record its fingerprint over SSH, update both TLS paths and restart Hysteria2 during a planned maintenance window. Update every client to the new fingerprint and verify reconnection. Keep the old configuration, certificate and key securely available for rollback until the new one works. Existing pins stop matching as soon as the new certificate is served.

Xray VLESS + XTLS-Vision + REALITY can coexist on TCP 443. For an existing Vision deployment, configure the client with the server public IPv4, TCP 443, its UUID, the `xtls-rprx-vision` flow, and the matching REALITY server name, public key and short ID. Keep the two services’ credentials separate. Use the [maintenance guide](vpn-maintenance.md) to diagnose an existing Xray service.
