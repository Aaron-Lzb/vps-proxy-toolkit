#!/usr/bin/env bash
# Install or restore only the VPS Proxy Toolkit maintenance commands.
set -euo pipefail

same_entry() {
  local first=$1 second=$2
  if [[ -L ${first} && -L ${second} ]]; then
    [[ $(readlink -- "${first}") == "$(readlink -- "${second}")" ]]
  elif [[ -f ${first} && ! -L ${first} && -f ${second} && ! -L ${second} ]]; then
    cmp -s -- "${first}" "${second}"
  else
    [[ ! -e ${first} && ! -L ${first} && ! -e ${second} && ! -L ${second} ]]
  fi
}

known_entry() {
  local path=$1 command_dir=${2:-${1%/*}}
  if [[ -L ${path} ]]; then
    [[ ${path##*/} == vpn-check ]] || return 1
    case "$(readlink -- "${path}")" in
      hysteria-check | "${command_dir}/hysteria-check") return 0 ;;
      *) return 1 ;;
    esac
  fi
  [[ -e ${path} ]] || return 0
  [[ -f ${path} && -r ${path} ]] || return 1
  case "${path##*/}" in
    vpn-check) grep -Fxq '# Osaka-Proxy read-only health inspection; no service/configuration changes.' "${path}" ;;
    hysteria-check) grep -Fxq '# Run read-only maintenance checks for Hysteria2 and optional Xray servers.' "${path}" ;;
    hysteria-update) grep -Fxq -e '# Update maintenance tools supplied by Aaron-Lzb/vps-proxy-toolkit.' -e '# Update maintenance tools supplied by Aaron-Lzb/vps-hysteria2.' "${path}" ;;
    *) return 1 ;;
  esac
}

replace_entries() {
  local from=$1 name
  for name in hysteria-check vpn-check hysteria-update; do
    if [[ -e ${from}/${name} || -L ${from}/${name} ]]; then
      cp -pP -- "${from}/${name}" "${stage}/next" &&
        mv -f -- "${stage}/next" "${bin}/${name}" || return 1
    else
      rm -f -- "${bin}/${name}" || return 1
    fi
  done
}

migrate_tools() (
  local bin=$1 source_dir=$2 action=$3 name stage=''
  local backup="${bin}/.vps-proxy-toolkit-backup" lock="${bin}/.vps-proxy-toolkit.lock"
  umask 077
  if ! mkdir -- "${lock}"; then
    printf 'Maintenance command directory is locked or unavailable.\n' >&2
    return 1
  fi
  trap '[[ -z ${stage} ]] || rm -rf -- "${stage}"; rmdir -- "${lock}"' EXIT
  trap 'exit 1' HUP INT TERM
  for name in hysteria-check vpn-check hysteria-update; do
    if ! known_entry "${bin}/${name}"; then
      printf 'Unrecognized %s installation. Review it manually before continuing.\n' "${name}" >&2
      return 1
    fi
  done
  if [[ -L ${backup} || ( -e ${backup} && ( ! -f ${backup}/snapshot || -L ${backup}/snapshot ) ) ]]; then
    printf 'Invalid maintenance backup directory. Review it before continuing.\n' >&2
    return 1
  fi

  if [[ -d ${backup} ]]; then
    for name in hysteria-check vpn-check hysteria-update; do
      if ! known_entry "${backup}/${name}" "${bin}"; then
        printf 'Unrecognized backup entry: %s\n' "${name}" >&2
        return 1
      fi
    done
  fi
  stage="$(mktemp -d "${bin}/.vps-proxy-toolkit.XXXXXX")" || return 1
  if [[ ${action} == --rollback ]]; then
    if [[ ! -d ${backup} ]]; then
      printf 'No original maintenance backup exists.\n' >&2
      return 1
    fi
    replace_entries "${backup}" || return 1
    printf 'Original maintenance commands restored. Backup retained at %s\n' "${backup}"
    return
  fi

  for name in check-status.sh update-tools.sh; do
    if [[ ! -f ${source_dir}/${name} ]] || ! bash -n "${source_dir}/${name}"; then
      printf 'Invalid maintenance script: %s\n' "${name}" >&2
      return 1
    fi
  done
  mkdir -- "${stage}/install" || return 1
  install -m 0755 "${source_dir}/check-status.sh" "${stage}/install/hysteria-check" &&
    install -m 0755 "${source_dir}/update-tools.sh" "${stage}/install/hysteria-update" &&
    ln -s hysteria-check "${stage}/install/vpn-check" || return 1
  if ! known_entry "${stage}/install/hysteria-check" || ! known_entry "${stage}/install/hysteria-update"; then
    printf 'Unrecognized maintenance scripts in the source checkout.\n' >&2
    return 1
  fi
  if [[ -d ${backup} ]]; then
    local installed=1 original=1
    for name in hysteria-check vpn-check hysteria-update; do
      same_entry "${bin}/${name}" "${stage}/install/${name}" || installed=0
      same_entry "${bin}/${name}" "${backup}/${name}" || original=0
    done
    if ((installed)); then
      printf 'Maintenance commands already installed. Original backup retained.\n'
      return
    fi
    if ((!original)); then
      printf 'Maintenance commands changed after migration. Review or roll back before rerunning.\n' >&2
      return 1
    fi
  else
    mkdir -- "${stage}/backup" || return 1
    for name in hysteria-check vpn-check hysteria-update; do
      if [[ -L ${bin}/${name} || -e ${bin}/${name} ]]; then
        cp -pP -- "${bin}/${name}" "${stage}/backup/${name}" || return 1
      fi
    done
    : >"${stage}/backup/snapshot" && mv -- "${stage}/backup" "${backup}" || return 1
  fi
  if replace_entries "${stage}/install"; then
    printf 'Maintenance commands installed. Original backup: %s\n' "${backup}"
  else
    printf 'Installation interrupted. Attempting to restore the original commands.\n' >&2
    replace_entries "${backup}" || printf 'Restore incomplete. Keep the backup and rerun --rollback.\n' >&2
    return 1
  fi
)

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  if ((EUID != 0)) || [[ $# -gt 1 || ( $# -eq 1 && $1 != --rollback ) ]]; then
    printf 'Usage: sudo bash scripts/migrate-maintenance.sh [--rollback]\n' >&2
    exit 1
  fi
  script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
  migrate_tools /usr/local/bin "${script_dir}" "${1:-}"
fi
