#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "${fixture}"' EXIT
# Load production functions without executing host diagnostics.
sed '/^printf '\''VPN maintenance status/,$d' "${root}/scripts/check-status.sh" >"${fixture}/functions.sh"
# shellcheck disable=SC1091
source "${fixture}/functions.sh"
# Exercise both unit layouts with no host service calls.
# shellcheck disable=SC2329
systemctl() {
  case "$1:$3:$4" in
    show:-p:LoadState)
      if [[ $2 == "${mock_unit}" || ${mock_ambiguous} == yes ]]; then printf 'loaded\n'
      else printf 'not-found\n'; fi ;;
    show:-p:Id) printf '%s\n' "$2" ;;
    show:-p:ActiveState) printf '%s\n' "${mock_active}" ;;
    show:-p:MainPID) printf '123\n' ;;
    *) return 1 ;;
  esac
}
ss() { printf '%s\n' "${mock_socket}"; }
check_service_errors() { :; }
is_trusted_service_binary() { return 1; }
read_service_args() { printf '%s\0' "${mock_args[@]}"; }
mock_unit=xray.service
mock_ambiguous=no
mock_active=active
mock_socket='LISTEN 0 4096 *:443 *:* users:(("oci-proxy-xray",pid=123,fd=3))'
mock_args=(/usr/local/bin/xray run -config /usr/local/etc/xray/config.json)
output="$(check_proxy_service Xray TCP xray.service oci-proxy-xray.service)"
[[ ${output} == *'[PASS] Xray: xray.service is active.'* && ${output} == *'service PID owns'* ]]
mock_unit=oci-proxy-xray.service
mock_args=(/usr/local/bin/oci-proxy-xray run -config=/etc/oci-proxy/xray/config.json)
output="$(check_proxy_service Xray TCP xray.service oci-proxy-xray.service)"
[[ ${output} == *'[PASS] Xray: oci-proxy-xray.service is active.'* && ${output} == *'service PID owns'* ]]
mock_active=inactive
output="$(check_proxy_service Xray TCP xray.service oci-proxy-xray.service 2>&1)"
[[ ${output} == *'[CRITICAL] Xray: oci-proxy-xray.service is inactive.'* ]]
mock_ambiguous=yes
output="$(check_proxy_service Xray TCP xray.service oci-proxy-xray.service)"
[[ ${output} == *'[WARN] Xray: ambiguous layout'* && ${output} != *'owns'* ]]
mock_ambiguous=no
mock_unit=''
output="$(check_proxy_service Xray TCP xray.service oci-proxy-xray.service)"
[[ ${output} == *'not installed; optional'* ]]
output="$(check_proxy_service Hysteria2 UDP hysteria-server.service oci-proxy-hysteria.service 2>&1)"
[[ ${output} == *'CRITICAL'*'no supported service unit'* ]]
mock_unit=oci-proxy-hysteria.service
mock_active=active
mock_args=(/usr/local/bin/oci-proxy-hysteria server -c "relative-secret.yaml" --disable-update-check)
output="$(check_proxy_service Hysteria2 UDP hysteria-server.service oci-proxy-hysteria.service)"
[[ ${output} == *'[WARN]'*'unambiguous config path'* && ${output} != *'relative-secret'* ]]
[[ $(resolve_service_config Hysteria2 /usr/local/bin/hysteria server --config /etc/hysteria/config.yaml) == /etc/hysteria/config.yaml ]]
[[ $(resolve_service_config Hysteria2 /usr/local/bin/oci-proxy-hysteria server -c /etc/oci-proxy/hysteria/config.yaml --disable-update-check) == /etc/oci-proxy/hysteria/config.yaml ]]
if resolve_service_config Xray /usr/local/bin/xray run -c /test.json -confdir /test; then exit 1; fi
if resolve_service_config Xray /usr/local/bin/xray run -c /test.json -c /extra.json; then exit 1; fi
mock_socket='LISTEN 0 4096 *:443 *:*'
output="$(check_listener_owner TCP 123)"
[[ ${output} == *'[WARN]'* && ${output} == *'ownership is unavailable'* ]]
mock_socket='UNCONN 0 0 *:443 *:* users:(("oci-proxy-hyste",pid=123,fd=3))'
output="$(check_listener_owner UDP 123)"
[[ ${output} == *'[PASS]'* ]]
output="$(check_listener_owner TCP 23 2>&1)"
[[ ${output} == *'[CRITICAL]'* ]]
mock_socket=''
output="$(check_listener_owner UDP 123 2>&1)"
[[ ${output} == *'[CRITICAL]'* ]]
printf 'VPN service selection, active configuration arguments, and listener checks passed.\n'
mock_xray() { [[ $1 == run && $2 == -dump ]] || return 99; printf 'SENSITIVE TEST SENTINEL\n'; return "${mock_validation}"; }
mock_validation=0
output="$(check_xray_config mock_xray "${fixture}/functions.sh" 2>&1)"
[[ ${output} == *'[PASS]'*'parsed and merged'* && ${output} != *SENTINEL* ]]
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

printf '{"tls":{"cert":"%s"},"auth":{"password":"SENSITIVE-SENTINEL"}}\n' "${cert_dir}/cert.pem" >"${tls_fixture}"
output="$(check_hysteria_tls "${tls_fixture}" 2>&1)"
[[ ${output} == *'self-signed'* && ${output} == *"SHA-256 fingerprint: ${pin}"* && ${output} != *SENSITIVE* ]]
printf 'Legacy JSON certificate detection passed.\n'

printf 'MemTotal: 1000 kB\nMemAvailable: 101 kB\nSwapTotal: 200 kB\nSwapFree: 150 kB\n' >"${fixture}/meminfo"
output="$(check_memory "${fixture}/meminfo")"
[[ ${output} == *'[PASS] Memory: 89%'* && ${output} == *'[INFO] Swap: 25%'* ]]
printf 'MemTotal: 1000 kB\nMemAvailable: 100 kB\nSwapTotal: 0 kB\nSwapFree: 0 kB\n' >"${fixture}/meminfo"
output="$(check_memory "${fixture}/meminfo")"
[[ ${output} == *'[WARN] Memory: 90%'* && ${output} == *'[INFO] Swap: none configured.'* ]]
printf 'Memory and swap calculations passed.\n'
