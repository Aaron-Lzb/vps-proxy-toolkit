#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "${fixture}"' EXIT
# Load production functions without executing host diagnostics.
sed '/^printf '\''VPN maintenance status/,$d' "${root}/scripts/check-status.sh" >"${fixture}/functions.sh"
# shellcheck disable=SC1091
source "${fixture}/functions.sh"
# Mock systemctl called by the sourced diagnostics.
# shellcheck disable=SC2329
systemctl() {
  case "$1" in
    show) printf '%s\n' "${mock_load}" ;;
    is-active) return "${mock_active}" ;;
  esac
}
ss() { printf '%s\n' "${mock_socket}"; }
check_service_errors() { :; }
mock_load=not-found
mock_active=0
mock_socket='LISTEN 0 4096 *:443 *:* users:(("xray",pid=1,fd=3))'
output="$(check_xray)"
[[ ${output} == *'not installed; optional'* ]]
mock_load=loaded
output="$(check_xray 2>&1)"
[[ ${output} == *'[PASS] Xray: xray.service is active.'* ]]
[[ ${output} == *'local listener belongs to xray'* ]]
mock_active=1
output="$(check_xray 2>&1)"
[[ ${output} == *'[CRITICAL] Xray: installed service is not active.'* ]]
mock_load=''
output="$(check_xray)"
[[ ${output} == *'[WARN] Xray: service unit is unavailable'* ]]
mock_socket='LISTEN 0 4096 *:443 *:*'
output="$(check_listener_owner TCP xray)"
[[ ${output} == *'[WARN]'* && ${output} == *'ownership is unavailable'* ]]
mock_socket='UNCONN 0 0 *:443 *:* users:(("hysteria",pid=1,fd=3))'
output="$(check_listener_owner UDP hysteria)"
[[ ${output} == *'[PASS]'* ]]
output="$(check_listener_owner TCP xray 2>&1)"
[[ ${output} == *'[CRITICAL]'* ]]
mock_socket=''
output="$(check_listener_owner UDP hysteria 2>&1)"
[[ ${output} == *'[CRITICAL]'* ]]
printf 'VPN service and listener checks passed.\n'
mock_xray() { printf 'SENSITIVE TEST SENTINEL\n'; return "${mock_validation}"; }
mock_validation=0
output="$(check_xray_config mock_xray "${fixture}/functions.sh" 2>&1)"
[[ ${output} == *'[PASS]'* && ${output} != *SENTINEL* ]]
mock_validation=1
output="$(check_xray_config mock_xray "${fixture}/functions.sh" 2>&1)"
[[ ${output} == *'[CRITICAL]'* && ${output} != *SENTINEL* ]]
output="$(check_xray_config mock_xray "${fixture}/absent" 2>&1)"
[[ ${output} == *'[WARN]'* ]]
printf 'Configuration validation and output privacy checks passed.\n'

# Exercise the same certificate generation and inspection used by both modes.
cert_dir="${fixture}/pinned"
bash "${root}/scripts/generate-pinned-cert.sh" "${cert_dir}" >"${fixture}/pin"
cp "${cert_dir}/cert.pem" "${fixture}/original-cert"
cp "${cert_dir}/key.pem" "${fixture}/original-key"
if bash "${root}/scripts/generate-pinned-cert.sh" "${cert_dir}" >/dev/null 2>&1; then
  printf 'Expected certificate generator to refuse an existing directory.\n' >&2
  exit 1
fi
cmp -s "${cert_dir}/cert.pem" "${fixture}/original-cert"
cmp -s "${cert_dir}/key.pem" "${fixture}/original-key"
tls_fixture="${fixture}/server.yaml"
printf 'tls:\n  cert: "%s" # leaf certificate\n' "${cert_dir}/cert.pem" >"${tls_fixture}"
pin=$(cut -d= -f2 "${fixture}/pin")

# A sentinel timer makes it possible to detect an unwanted Certbot check.
certbot() { return 0; }
systemctl() {
  case "$1" in
    list-unit-files) printf 'certbot.timer enabled\n' ;;
    is-active) return "${mock_active}" ;;
  esac
}
mock_active=0
output="$(check_hysteria_tls "${tls_fixture}" 2>&1)"
[[ ${output} == *'self-signed'* && ${output} == *"SHA-256 fingerprint: ${pin}"* ]]
[[ ${output} == *'[PASS] TLS certificate: valid'* && ${output} != *'Certbot renewal:'* ]]

# Override the clock conversion to exercise expiry without altering the certificate.
# shellcheck disable=SC2329
output="$(date_to_epoch() { printf '1\n'; }; check_hysteria_tls "${tls_fixture}" 2>&1)"
[[ ${output} == *'[CRITICAL] TLS certificate: expired.'* && ${output} != *'Certbot renewal:'* ]]

printf 'tls:\n  cert: /etc/letsencrypt/live/example.invalid/fullchain.pem\n' >"${tls_fixture}"
output="$(check_hysteria_tls "${tls_fixture}" 2>&1)"
[[ ${output} == *'[PASS] Certbot renewal: certbot.timer is active.'* ]]
mock_active=1
output="$(check_hysteria_tls "${tls_fixture}" 2>&1)"
[[ ${output} == *'[WARN] Certbot renewal:'* ]]
[[ ${output} != *'self-signed'* && ${output} != *'SHA-256 fingerprint:'* ]]
printf 'TLS mode detection, expiry, renewal timer, and certificate overwrite protection passed.\n'
