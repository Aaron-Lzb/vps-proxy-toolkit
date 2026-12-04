#!/usr/bin/env bash

# Run read-only maintenance checks for Hysteria2 and optional Xray servers.
# Installed usage: vpn-check [PUBLIC_IP_OR_DOMAIN] (links to hysteria-check).
# Repository usage: bash scripts/check-status.sh [PUBLIC_IP_OR_DOMAIN]
#
# The script never restarts services, renews certificates, refreshes package
# metadata, installs updates, or changes configuration. Root is not required,
# although sudo may allow certificate and service details to be read.

set -uo pipefail

readonly TARGET="${1:-}"
readonly TLS_WARNING_DAYS=30
readonly DISK_WARNING_PERCENT=80
readonly DISK_CRITICAL_PERCENT=90
readonly GREEN=$'\033[32m'
readonly CYAN=$'\033[36m'
readonly YELLOW=$'\033[33m'
readonly RED=$'\033[31m'
readonly RESET=$'\033[0m'

color_stdout=0
color_stderr=0

# Enable colors only for interactive output. Check stdout and stderr
# independently so redirecting either stream never adds escape sequences to it.
if [[ -z ${NO_COLOR+x} && ${TERM:-} != "dumb" ]]; then
  [[ -t 1 ]] && color_stdout=1
  [[ -t 2 ]] && color_stderr=1
fi

readonly color_stdout
readonly color_stderr

warnings=()
criticals=()

print_stdout_status() {
  local color=$1
  local label=$2
  local message=$3

  if [[ ${color_stdout} -eq 1 ]]; then
    printf '%s[%s]%s %s\n' "${color}" "${label}" "${RESET}" "${message}"
  else
    printf '[%s] %s\n' "${label}" "${message}"
  fi
}

print_stderr_status() {
  local color=$1
  local label=$2
  local message=$3

  if [[ ${color_stderr} -eq 1 ]]; then
    printf '%s[%s]%s %s\n' "${color}" "${label}" "${RESET}" "${message}" >&2
  else
    printf '[%s] %s\n' "${label}" "${message}" >&2
  fi
}

pass() {
  print_stdout_status "${GREEN}" "PASS" "$1"
}

info() {
  print_stdout_status "${CYAN}" "INFO" "$1"
}

warn() {
  print_stdout_status "${YELLOW}" "WARN" "$1"
  warnings+=("$1")
}

critical() {
  print_stderr_status "${RED}" "CRITICAL" "$1"
  criticals+=("$1")
}

print_findings() {
  local finding

  printf 'Findings:\n' >&2
  for finding in "${criticals[@]}"; do
    if [[ ${color_stderr} -eq 1 ]]; then
      printf -- '- %sCRITICAL:%s %s\n' "${RED}" "${RESET}" "${finding}" >&2
    else
      printf -- '- CRITICAL: %s\n' "${finding}" >&2
    fi
  done
  for finding in "${warnings[@]}"; do
    if [[ ${color_stderr} -eq 1 ]]; then
      printf -- '- %sWARNING:%s %s\n' "${YELLOW}" "${RESET}" "${finding}" >&2
    else
      printf -- '- WARNING: %s\n' "${finding}" >&2
    fi
  done
}

# Read the certificate path from the tls.cert field used by this project.
discover_certificate_path() {
  local format
  format="$(awk 'NF {print substr($1,1,1); exit}' "$1")"
  if [[ ${format} == '{' ]]; then
    # The legacy installer writes JSON under a .yaml filename.
    python3 -IB -c 'import json, sys
with open(sys.argv[1]) as config:
    path = json.load(config)["tls"]["cert"]
if isinstance(path, str) and path.startswith("/") and path.isprintable():
    print(path)
else:
    sys.exit(1)' "$1" 2>/dev/null
    return
  fi
  awk '
    /^[[:space:]]*(#|$)/ { next }
    {
      current_indent = match($0, /[^[:space:]]/) - 1
      if (!in_tls && $0 ~ /^tls:[[:space:]]*(#.*)?$/) {
        in_tls = 1
        tls_indent = current_indent
        next
      }
      if (in_tls && current_indent <= tls_indent) {
        exit
      }
      if (in_tls && $0 ~ /^[[:space:]]*cert:[[:space:]]*/) {
        value = $0
        sub(/^[[:space:]]*cert:[[:space:]]*/, "", value)
        sub(/[[:space:]]+#.*$/, "", value)
        sub(/[[:space:]]+$/, "", value)
        print value
        exit
      }
    }
  ' "$1"
}

# GNU date is expected on Ubuntu; the BSD form also supports local review.
date_to_epoch() {
  local date_value=$1
  local epoch

  if epoch="$(date -d "${date_value}" +%s 2>/dev/null)"; then
    printf '%s\n' "${epoch}"
    return 0
  fi

  if epoch="$(date -j -f '%b %e %T %Y %Z' "${date_value}" +%s 2>/dev/null)"; then
    printf '%s\n' "${epoch}"
    return 0
  fi

  return 1
}

is_ipv4() {
  local address=$1
  local -a address_octets
  local octet
  local octet_value

  [[ ${address} =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1

  IFS=. read -r -a address_octets <<<"${address}"
  for octet in "${address_octets[@]}"; do
    octet_value=$((10#${octet}))
    [[ ${octet_value} -le 255 ]] || return 1
  done
}

# Reject private, link-local, documentation, benchmark, multicast, and other
# special-use ranges so a cloud-provider private address is never accepted as
# the VPS public IPv4 address.
is_public_ipv4() {
  local address=$1
  local -a address_octets
  local first
  local second
  local third

  is_ipv4 "${address}" || return 1
  IFS=. read -r -a address_octets <<<"${address}"
  first=$((10#${address_octets[0]}))
  second=$((10#${address_octets[1]}))
  third=$((10#${address_octets[2]}))

  ((first != 0 && first != 10 && first != 127 && first < 224)) || return 1
  ((first != 100 || second < 64 || second > 127)) || return 1
  ((first != 169 || second != 254)) || return 1
  ((first != 172 || second < 16 || second > 31)) || return 1
  ((first != 192 || second != 0 || (third != 0 && third != 2))) || return 1
  ((first != 192 || second != 88 || third != 99)) || return 1
  ((first != 192 || second != 168)) || return 1
  ((first != 198 || (second != 18 && second != 19))) || return 1
  ((first != 198 || second != 51 || third != 100)) || return 1
  ((first != 203 || second != 0 || third != 113)) || return 1
}

fetch_public_ipv4() {
  local endpoint=$1

  if command -v curl >/dev/null 2>&1; then
    if curl --ipv4 --fail --silent --connect-timeout 2 --max-time 3 "${endpoint}" 2>/dev/null; then
      return 0
    fi
  fi

  if command -v wget >/dev/null 2>&1; then
    if wget -4 --quiet --timeout=3 --tries=1 --output-document=- "${endpoint}" 2>/dev/null; then
      return 0
    fi
  fi

  return 1
}

detect_public_ipv4() {
  local candidate
  local endpoint

  for endpoint in "https://api.ipify.org" "https://checkip.amazonaws.com"; do
    if candidate="$(fetch_public_ipv4 "${endpoint}")"; then
      candidate="$(tr -d '[:space:]' <<<"${candidate}")"
      if is_public_ipv4 "${candidate}"; then
        printf '%s\n' "${candidate}"
        return 0
      fi
    fi
  done

  return 1
}

check_listener_owner() {
  local protocol=$1 pid=$2 sockets
  if ! command -v ss >/dev/null 2>&1; then
    warn "${protocol} 443 ownership: ss is unavailable."
    return
  fi
  local flag=-t
  [[ ${protocol} == UDP ]] && flag=-u
  if ! sockets="$(ss -H -l -n -p "${flag}" 'sport = :443' 2>/dev/null)"; then
    warn "${protocol} 443 ownership: unable to inspect local sockets."
  elif [[ -z ${sockets} ]]; then
    critical "${protocol} 443: no local listener."
  elif [[ ${sockets} == *"pid=${pid},"* ]]; then
    pass "${protocol} 443: the service PID owns a local listener; external reachability is not tested."
  elif grep -qv 'users:(' <<<"${sockets}"; then
    warn "${protocol} 443: listener exists, but process ownership is unavailable; use sudo."
  else
    critical "${protocol} 443: the selected service PID does not own the listener."
  fi
}

check_service_errors() {
  local unit=$1 count
  if [[ ${EUID} -ne 0 ]] || ! command -v journalctl >/dev/null 2>&1; then
    warn "${unit} logs: unable to verify full journal access; use sudo with journalctl installed."
  elif count="$(journalctl -q -u "${unit}" --since '24 hours ago' -p err --no-pager -o json 2>/dev/null | awk 'END {print NR+0}')"; then
    if [[ ${count} -gt 0 ]]; then
      warn "${unit} logs: ${count} error-level entries in the available journal for the last 24 hours; review privately."
    else
      info "${unit} logs: no error-level entries in the available journal for the last 24 hours; retention may be incomplete."
    fi
  else
    warn "${unit} logs: journal could not be queried."
  fi
}

check_network_traffic() {
  local routes iface output rc version device day day_rx day_tx day_total day_rate month month_rx month_tx remaining
  if ! command -v vnstat >/dev/null 2>&1; then
    info 'Network traffic: vnStat is not installed (optional).'
    return
  fi
  if ! command -v systemctl >/dev/null 2>&1 || ! systemctl is-active --quiet vnstat.service 2>/dev/null; then
    warn 'Network traffic: vnStat service is not active or its state cannot be verified.'
    return
  fi
  if ! command -v ip >/dev/null 2>&1 || ! routes="$(ip -4 route show default 2>/dev/null)"; then
    warn 'Network traffic: default IPv4 interface could not be determined.'
    return
  fi
  iface="$(awk '{for (i=1; i<NF; i++) if ($i == "dev" && !seen[$(i+1)]++) print $(i+1)}' <<<"${routes}")"
  if [[ ${iface} == *$'\n'* ]]; then
    warn 'Network traffic: multiple default IPv4 interfaces; no interface was selected.'
    return
  fi
  if [[ -z ${iface} ]]; then
    warn 'Network traffic: no default IPv4 interface was found.'
    return
  fi
  if output="$(LC_ALL=C vnstat -i "${iface}" --oneline 2>&1)"; then rc=0; else rc=$?; fi
  if [[ ${output} == *'No data.'* && ${output} == *'database creation'* ]]; then
    info "Network traffic: ${iface} has no history yet; vnStat begins collecting after installation."
    return
  elif ((rc != 0)); then
    warn "Network traffic: vnStat cannot query ${iface}; check its database and monitored interfaces."
    return
  fi
  IFS=';' read -r version device day day_rx day_tx day_total day_rate month month_rx month_tx remaining <<<"${output}"
  if [[ ${version} != 1 || ${device} != "${iface}" || ! ${day} =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ || ! ${month} =~ ^[0-9]{4}-[0-9]{2}$ || -z ${day_rx} || -z ${day_tx} || -z ${day_total} || -z ${day_rate} || -z ${month_rx} || -z ${month_tx} || -z ${remaining} ]]; then
    warn "Network traffic: vnStat returned an unrecognized summary for ${iface}."
    return
  fi
  if [[ ${day} != "$(date +%F)" || ${month} != "$(date +%Y-%m)" ]]; then
    warn "Network traffic: vnStat did not return current local day/month totals for ${iface}."
    return
  fi
  pass "Network traffic: vnStat is active and monitoring ${iface}."
  info "Network traffic (${iface}): today RX ${day_rx}, TX ${day_tx}; this month RX ${month_rx}, TX ${month_tx}."
  info 'Network traffic: interface totals include all traffic, not per-proxy usage or AWS billing.'
}

read_service_args() {
  local pid=$1 argument
  local -a args=()
  # Read argv directly. Never evaluate or print ExecStart or process arguments.
  while IFS= read -r -d '' argument; do args+=("${argument}"); done <"/proc/${pid}/cmdline"
  if (("${#args[@]}" > 0)); then printf '%s\0' "${args[@]}"; fi
}

resolve_service_config() {
  local kind=$1 binary=$2 argument config='' count=0
  shift 2
  case "${kind}:${binary##*/}" in
    Hysteria2:hysteria | Hysteria2:oci-proxy-hysteria) [[ ${1:-} == server ]] || return 1 ;;
    Xray:xray | Xray:oci-proxy-xray) [[ ${1:-} == run ]] || return 1 ;;
    *) return 1 ;;
  esac
  [[ ${binary} == /* ]] || return 1
  shift
  while (($#)); do
    argument=$1
    shift
    case "${argument}" in
      -c | --config | -config)
        (($#)) || return 1
        config=$1
        shift
        count=$((count + 1))
        ;;
      -c=* | --config=* | -config=*)
        config=${argument#*=}
        count=$((count + 1))
        ;;
      --disable-update-check) [[ ${kind} == Hysteria2 ]] || return 1 ;;
      *) return 1 ;;
    esac
  done
  if ((count == 1)) && [[ ${config} == /* && ${config} != *[[:cntrl:]]* ]]; then
    printf '%s\n' "${config}"
  else
    return 1
  fi
}

check_xray_config() {
  local binary=$1 config=$2
  if [[ ! -f ${config} || ! -r ${config} ]]; then
    warn 'Xray configuration: the active configuration file is missing or unreadable.'
  # -test constructs the server, including file loggers. Dump mode only
  # loads/merges the file; suppress its output because it contains credentials.
  elif XRAY_LOCATION_CONFDIR='' "${binary}" run -dump -config "${config}" >/dev/null 2>&1; then
    pass 'Xray configuration: active file parsed and merged; runtime validation was not performed.'
  else
    critical 'Xray configuration: unable to parse or merge the active file. Inspect privately.'
  fi
}

is_trusted_service_binary() {
  local binary=$1 pid=$2 metadata mode
  # Never execute a path taken from argv unless it is an expected,
  # administrator-owned binary and matches the running executable.
  case "${binary}" in
    /usr/local/bin/hysteria | /usr/local/bin/oci-proxy-hysteria | /usr/local/bin/xray | /usr/local/bin/oci-proxy-xray | /usr/bin/hysteria | /usr/bin/xray) ;;
    *) return 1 ;;
  esac
  [[ ! -L ${binary} && -x ${binary} && ${binary} -ef /proc/${pid}/exe ]] || return 1
  metadata="$(stat -Lc '%u %a' -- "${binary}" 2>/dev/null)" || return 1
  mode=${metadata#* }
  [[ ${metadata%% *} == 0 && ${mode} =~ ^[0-7]{3,4}$ ]] && (( (8#${mode} & 022) == 0 ))
}

check_proxy_service() {
  local kind=$1 protocol=$2 unit load id selected='' selected_id='' pid binary config version argument state
  local -a args=()
  shift 2
  if ! command -v systemctl >/dev/null 2>&1; then
    warn "${kind}: service state unavailable because systemctl is missing."
    return
  fi
  for unit in "$@"; do
    load="$(systemctl show "${unit}" -p LoadState --value 2>/dev/null)" || {
      if [[ ${load} != not-found ]]; then
        warn "${kind}: unable to verify all supported service names."
        return
      fi
    }
    [[ ${load} != not-found ]] || continue
    if [[ ${load} != loaded ]]; then
      warn "${kind}: ${unit} exists but is not loaded; review systemd."
      return
    fi
    if ! id="$(systemctl show "${unit}" -p Id --value 2>/dev/null)" || [[ -z ${id} ]]; then
      warn "${kind}: unable to identify the service unit."
      return
    fi
    if [[ -n ${selected_id} && ${id} != "${selected_id}" ]]; then
      warn "${kind}: ambiguous layout; multiple supported service units exist. Skipping service-specific checks."
      return
    fi
    selected=${unit}
    selected_id=${id}
  done

  if [[ -z ${selected} ]]; then
    if [[ ${kind} == Xray ]]; then
      info 'Xray: not installed; optional for Hysteria2-only deployments.'
    else
      critical 'Hysteria2: no supported service unit was found.'
    fi
    return
  fi
  state="$(systemctl show "${selected}" -p ActiveState --value 2>/dev/null)" || state=''
  case "${state}" in
    active) ;;
    inactive|failed|deactivating)
      critical "${kind}: ${selected} is ${state}."
      check_service_errors "${selected}"
      return ;;
    *)
      warn "${kind}: service is transitioning or its active state is unavailable."
      return ;;
  esac
  pass "${kind}: ${selected} is active."
  case "$(systemctl is-enabled "${selected}" 2>/dev/null)" in
    enabled) info "${kind}: ${selected} is enabled at boot." ;;
    disabled) warn "${kind}: ${selected} is disabled at boot." ;;
    *) info "${kind}: boot enablement could not be verified." ;;
  esac
  check_service_errors "${selected}"

  if ! pid="$(systemctl show "${selected}" -p MainPID --value 2>/dev/null)" || [[ ! ${pid} =~ ^[1-9][0-9]*$ ]]; then
    warn "${kind}: the running service PID could not be verified."
    return
  fi
  check_listener_owner "${protocol}" "${pid}"
  while IFS= read -r -d '' argument; do args+=("${argument}"); done < <(read_service_args "${pid}" 2>/dev/null)
  if ((${#args[@]} == 0)) || ! config="$(resolve_service_config "${kind}" "${args[@]}")"; then
    warn "${kind}: an unambiguous config path could not be read from the running service; review its startup arguments or rerun with sudo."
    return
  fi
  if [[ $(systemctl show "${selected}" -p MainPID --value 2>/dev/null) != "${pid}" ]]; then
    warn "${kind}: service changed during inspection; rerun the check."
    return
  fi
  binary=${args[0]}
  if is_trusted_service_binary "${binary}" "${pid}"; then
    version="$("${binary}" version 2>/dev/null | grep -Eom 1 'v?[0-9]+\.[0-9]+\.[0-9]+')"
    if [[ -n ${version} ]]; then
      info "${kind} version: ${version}."
    else
      warn "${kind} version: unable to determine."
    fi
    if [[ ${kind} == Xray ]]; then check_xray_config "${binary}" "${config}"; fi
  else
    warn "${kind}: unable to verify the expected executable on disk; version and executable-based checks skipped."
  fi
  if [[ ${kind} == Hysteria2 ]]; then
    check_hysteria_tls "${config}"
  else
    info 'Xray REALITY: no ordinary local TLS certificate check is applied.'
  fi
}

check_host_firewall() {
  local manager active=''
  command -v systemctl >/dev/null 2>&1 || return
  for manager in ufw firewalld nftables netfilter-persistent; do
    if systemctl is-active --quiet "${manager}.service" 2>/dev/null; then
      active+=" ${manager}"
    fi
  done
  info "Host firewall management:${active:- no known manager reported active}. Rule effectiveness and provider firewall were not verified."
}

check_memory() {
  local memory="" swap=""
  read -r memory swap < <(awk '
    /^MemTotal:/ { total=$2 }
    /^MemAvailable:/ { available=$2 }
    /^SwapTotal:/ { st=$2 }
    /^SwapFree:/ { sf=$2 }
    END {
      ram="-"; swap="-"
      if (total>0 && available!="" && available>=0 && available<=total)
        ram=int((total-available)*100/total)
      if (st!="" && sf!="" && st>=0 && sf>=0 && sf<=st)
        swap=(st==0 ? "none" : int((st-sf)*100/st))
      print ram, swap
    }' "$1" 2>/dev/null)
  if [[ ${memory} =~ ^[0-9]+$ ]]; then
    if ((memory >= 90)); then warn "Memory: ${memory}% used (MemAvailable basis)."; else pass "Memory: ${memory}% used (MemAvailable basis)."; fi
  else
    warn 'Memory: available-memory statistics could not be read.'
  fi
  case "${swap}" in
    none) info 'Swap: none configured.' ;;
    -|'') info 'Swap: statistics unavailable.' ;;
    *) info "Swap: ${swap}% used." ;;
  esac
}

check_system_resources() {
  local value
  if [[ -r /proc/uptime ]]; then
    value="$(awk '{printf "%.0f", $1/3600}' /proc/uptime)"
    info "Uptime: approximately ${value} hour(s)."
  else
    warn 'Uptime: unavailable.'
  fi
  if [[ -r /proc/loadavg ]]; then
    value="$(awk '{print $1, $2, $3}' /proc/loadavg)"
    info "CPU load averages (1/5/15 minutes): ${value}; load is not CPU utilization."
  else
    warn 'CPU load: unavailable.'
  fi
  check_memory /proc/meminfo
  if ! command -v ip >/dev/null 2>&1; then
    warn 'Default IPv4 route: ip command unavailable.'
  elif value="$(ip -4 route show default 2>/dev/null)"; then
    if [[ -n ${value} ]]; then
      pass 'Default IPv4 route: present; external reachability is not tested.'
    else
      critical 'Default IPv4 route: absent.'
    fi
  else
    warn 'Default IPv4 route: unable to inspect.'
  fi
}

check_certbot_timer() {
  # Inspect the renewal timer without attempting renewal.
  local timer_units active_timer timer_unit
  if ! command -v certbot >/dev/null 2>&1; then
    warn "Certbot renewal: certbot is unavailable."
  elif ! command -v systemctl >/dev/null 2>&1; then
    warn "Certbot renewal: unable to inspect timers because systemctl is unavailable."
  elif timer_units="$(systemctl list-unit-files --type=timer --no-legend --no-pager 2>/dev/null | awk '$1 ~ /certbot/ && $1 ~ /\.timer$/ { print $1 }')"; then
    if [[ -z ${timer_units} ]]; then
      warn "Certbot renewal: no Certbot systemd timer was found."
    else
      active_timer=""
      while IFS= read -r timer_unit; do
        if systemctl is-active --quiet "${timer_unit}" 2>/dev/null; then
          active_timer="${timer_unit}"
          break
        fi
      done <<<"${timer_units}"

      if [[ -n ${active_timer} ]]; then
        pass "Certbot renewal: ${active_timer} is active."
      else
        warn "Certbot renewal: Certbot timer unit(s) exist, but none are active."
      fi
    fi
  else
    warn "Certbot renewal: systemd timer state could not be read."
  fi
}

check_custom_certificate() {
  local certificate=$1 subject issuer fingerprint
  if ! subject="$(openssl x509 -in "${certificate}" -noout -subject -nameopt RFC2253 2>/dev/null)" ||
     ! issuer="$(openssl x509 -in "${certificate}" -noout -issuer -nameopt RFC2253 2>/dev/null)"; then
    warn 'TLS certificate management: unable to identify certificate issuer.'
  elif [[ ${subject#subject=} == "${issuer#issuer=}" ]] &&
       openssl verify -no_check_time -check_ss_sig -CAfile "${certificate}" "${certificate}" >/dev/null 2>&1; then
    info 'TLS certificate management: self-signed; check the pin on each client. Certbot is not needed.'
    if fingerprint="$(openssl x509 -in "${certificate}" -noout -fingerprint -sha256 2>/dev/null)" &&
       [[ ${fingerprint#*=} =~ ^([[:xdigit:]]{2}:){31}[[:xdigit:]]{2}$ ]]; then
      info "TLS certificate SHA-256 fingerprint: ${fingerprint#*=}"
    else
      warn 'TLS certificate: unable to read the SHA-256 fingerprint.'
    fi
  else
    info 'TLS certificate management: custom certificate path; verify the renewal method separately.'
  fi
}

check_ssh_policy() {
  local policy setting
  if ! policy="$(/usr/sbin/sshd -T 2>/dev/null)"; then
    info 'SSH: unable to inspect global authentication settings; try sudo.'
    return
  fi
  for setting in 'pubkeyauthentication yes' 'passwordauthentication no' 'kbdinteractiveauthentication no' 'permitrootlogin no'; do
    if ! grep -Fxq "${setting}" <<<"${policy}"; then
      warn 'SSH: global settings differ from the recommended public-key setup.'
      return
    fi
  done
  info 'SSH: global public-key settings match; per-connection Match rules and actual logins were not tested.'
}

check_hysteria_tls() {
  # Inspect the certificate used by the configured Hysteria2 server.
  local config_file=$1
  local certificate_path="" certificate_end_line certificate_end_date certificate_read_status
  local certificate_end_epoch current_epoch seconds_remaining days_remaining
  if [[ ! -e ${config_file} && -x ${config_file%/*} ]]; then
    critical 'TLS certificate: the active configuration file was not found.'
  elif [[ ! -f ${config_file} || ! -r ${config_file} ]]; then
    warn "TLS certificate: the active configuration is unreadable; sudo may provide access."
  else
    certificate_path="$(discover_certificate_path "${config_file}")" || certificate_path=""
    certificate_path="${certificate_path#\"}"
    certificate_path="${certificate_path%\"}"
    certificate_path="${certificate_path#\'}"
    certificate_path="${certificate_path%\'}"

    if [[ ${certificate_path} == /etc/letsencrypt/live/* ]]; then
      info "TLS certificate management: Certbot (standard Let's Encrypt path)."
      check_certbot_timer
    fi

    if [[ -z ${certificate_path} ]]; then
      warn "TLS certificate: unable to read tls.cert from the active configuration."
    elif [[ ${certificate_path} != /* ]]; then
      critical "TLS certificate: the configured certificate path is not absolute."
    elif [[ ! -f ${certificate_path} || ! -r ${certificate_path} ]]; then
      warn "TLS certificate: the configured certificate file is unreadable or missing; unable to verify."
    elif ! command -v openssl >/dev/null 2>&1; then
      warn "TLS certificate: unable to inspect it because openssl is unavailable."
    else
      certificate_end_line="$(openssl x509 -noout -enddate -in "${certificate_path}" 2>/dev/null)"
      certificate_read_status=$?
      certificate_end_date="${certificate_end_line#notAfter=}"

      if [[ ${certificate_read_status} -ne 0 || -z ${certificate_end_date} || ${certificate_end_date} == "${certificate_end_line}" ]]; then
        critical "TLS certificate: the configured certificate could not be parsed."
        return
      fi
      if [[ ${certificate_path} != /etc/letsencrypt/live/* ]]; then
        check_custom_certificate "${certificate_path}"
      fi

      if certificate_end_epoch="$(date_to_epoch "${certificate_end_date}")"; then
        current_epoch="$(date +%s)"
        seconds_remaining=$((certificate_end_epoch - current_epoch))

        if [[ ${seconds_remaining} -le 0 ]]; then
          critical "TLS certificate: expired."
        else
          days_remaining=$((seconds_remaining / 86400))
          if [[ ${days_remaining} -le ${TLS_WARNING_DAYS} ]]; then
            warn "TLS certificate: valid, but only ${days_remaining} day(s) remain."
          else
            pass "TLS certificate: valid for approximately ${days_remaining} more day(s)."
          fi
        fi
      elif openssl x509 -checkend 0 -noout -in "${certificate_path}" >/dev/null 2>&1; then
        info "TLS certificate: valid, but remaining days could not be calculated."
      else
        critical "TLS certificate: expired or unreadable."
      fi
    fi
  fi
}

printf 'VPN maintenance status\n'
printf 'Read-only diagnostics; sudo may reveal additional details.\n\n'
printf 'Hysteria2 / TLS\n'

check_proxy_service Hysteria2 UDP hysteria-server.service oci-proxy-hysteria.service

# 5. Pending Ubuntu security updates from existing local APT metadata only.
printf '\nSystem / Security\n'
os_id="unknown"
os_pretty_name="Unknown"
if [[ -r /etc/os-release ]]; then
  os_id="$(awk -F= '$1 == "ID" { value=$2; gsub(/^"|"$/, "", value); print value; exit }' /etc/os-release)"
  os_pretty_name="$(awk -F= '$1 == "PRETTY_NAME" { value=substr($0, index($0, "=") + 1); gsub(/^"|"$/, "", value); print value; exit }' /etc/os-release)"
fi

apt_metadata_found=0
if [[ -d /var/lib/apt/lists ]]; then
  for apt_metadata_file in /var/lib/apt/lists/*_Packages* /var/lib/apt/lists/*_InRelease; do
    if [[ -f ${apt_metadata_file} ]]; then
      apt_metadata_found=1
      break
    fi
  done
fi

if [[ ${os_id} != "ubuntu" ]]; then
  info "Security updates: not classified because this system is not detected as Ubuntu."
elif ! command -v apt >/dev/null 2>&1; then
  info "Security updates: unavailable because apt is not installed."
elif [[ ${apt_metadata_found} -eq 0 ]]; then
  info "Security updates: unavailable because local APT metadata was not found."
elif apt_output="$(apt list --upgradable 2>/dev/null)"; then
  security_update_count="$(awk 'NR > 1 && /-security/ { count++ } END { print count + 0 }' <<<"${apt_output}")"
  if [[ ${security_update_count} -gt 0 ]]; then
    warn "Security updates: ${security_update_count} pending update(s) shown by local APT metadata."
  else
    pass "Security updates: none shown by local APT metadata."
  fi
else
  info "Security updates: local APT metadata could not be read."
fi

# 6. Ubuntu/Debian reboot-required marker.
if [[ ${os_id} == "ubuntu" || ${os_id} == "debian" ]]; then
  if [[ -e /var/run/reboot-required ]]; then
    warn "Reboot: required by installed updates."
  else
    pass "Reboot: no reboot-required marker is present."
  fi
else
  info "Reboot: the Ubuntu/Debian reboot marker is not applicable."
fi

# 7. Root filesystem use.
disk_usage="$(df -P / 2>/dev/null | awk 'NR == 2 { gsub(/%/, "", $5); print $5 }')"
if [[ ! ${disk_usage} =~ ^[0-9]+$ ]]; then
  warn "Root filesystem: usage could not be determined."
elif [[ ${disk_usage} -ge ${DISK_CRITICAL_PERCENT} ]]; then
  critical "Root filesystem: ${disk_usage}% used."
elif [[ ${disk_usage} -ge ${DISK_WARNING_PERCENT} ]]; then
  warn "Root filesystem: ${disk_usage}% used."
else
  pass "Root filesystem: ${disk_usage}% used."
fi

# 8. Operating system version.
info "Operating system: ${os_pretty_name:-Unknown}."

# 10. Detect or validate the public IPv4. Domain arguments retain the existing
# DNS-resolution behavior for backward compatibility.
printf '\nNetwork / Service logs\n'
if [[ -z ${TARGET} ]]; then
  if detect_public_ipv4 >/dev/null; then
    pass "Public IPv4: detected automatically."
  else
    critical "Public IPv4: automatic detection failed. Run: hysteria-check <PUBLIC_IP>"
  fi
elif is_public_ipv4 "${TARGET}"; then
  pass "Public IPv4: the manually supplied address is valid."
elif is_ipv4 "${TARGET}" || [[ ${TARGET} =~ ^[0-9.]+$ ]]; then
  critical "Public IPv4: the supplied address is invalid or not publicly routable."
elif ! command -v dig >/dev/null 2>&1; then
  warn "DNS resolution: unable to check the supplied domain because dig is unavailable."
elif dns_output="$(dig +short "${TARGET}" 2>/dev/null)"; then
  if [[ -n ${dns_output} ]]; then
    pass "DNS resolution: the supplied domain returned a record."
  else
    critical "DNS resolution: the supplied domain returned no records."
  fi
else
  critical "DNS resolution: lookup failed for the supplied domain."
fi

printf '\nXray / REALITY\n'
check_proxy_service Xray TCP xray.service oci-proxy-xray.service
printf '\nSystem / Network\n'
check_system_resources
check_ssh_policy
check_host_firewall
printf '\nNetwork Traffic\n'
check_network_traffic

printf '\n'
if [[ ${#criticals[@]} -gt 0 ]]; then
  if [[ ${color_stderr} -eq 1 ]]; then
    printf 'Overall status: %sCRITICAL (%d critical, %d warning)%s\n' "${RED}" "${#criticals[@]}" "${#warnings[@]}" "${RESET}" >&2
  else
    printf 'Overall status: CRITICAL (%d critical, %d warning)\n' "${#criticals[@]}" "${#warnings[@]}" >&2
  fi
  print_findings
  exit 1
fi

if [[ ${#warnings[@]} -gt 0 ]]; then
  if [[ ${color_stderr} -eq 1 ]]; then
    printf 'Overall status: %sATTENTION REQUIRED (%d warning)%s\n' "${YELLOW}" "${#warnings[@]}" "${RESET}" >&2
  else
    printf 'Overall status: ATTENTION REQUIRED (%d warning)\n' "${#warnings[@]}" >&2
  fi
  print_findings
  exit 1
fi

if [[ ${color_stdout} -eq 1 ]]; then
  printf 'Overall status: %sHEALTHY%s\n' "${GREEN}" "${RESET}"
else
  printf 'Overall status: HEALTHY\n'
fi
exit 0
