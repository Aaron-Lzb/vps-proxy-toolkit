#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "${fixture}"' EXIT
# shellcheck source=scripts/migrate-maintenance.sh
source "${root}/scripts/migrate-maintenance.sh"
# shellcheck source=scripts/update-tools.sh
source "${root}/scripts/update-tools.sh"

mode_of() {
  if stat -c '%a' "$1" 2>/dev/null; then return; fi
  stat -f '%Lp' "$1"
}

for layout in standard legacy; do
  bin="${fixture}/${layout}"
  mkdir -- "${bin}"
  if [[ ${layout} == standard ]]; then
    cp -- "${root}/scripts/check-status.sh" "${bin}/hysteria-check"
    printf '#!/bin/bash\n# Update maintenance tools supplied by Aaron-Lzb/vps-hysteria2.\n' >"${bin}/hysteria-update"
    ln -s "${bin}/hysteria-check" "${bin}/vpn-check"
  else
    printf '#!/bin/bash\n# Osaka-Proxy read-only health inspection; no service/configuration changes.\n' >"${bin}/vpn-check"
    chmod 0750 "${bin}/vpn-check"
    if valid_update_targets "${bin}/hysteria-check" "${bin}/vpn-check"; then exit 1; fi
  fi
  mkdir -- "${bin}/original"
  for name in hysteria-check vpn-check hysteria-update; do
    if [[ -e ${bin}/${name} || -L ${bin}/${name} ]]; then
      cp -pP -- "${bin}/${name}" "${bin}/original/${name}"
    fi
  done
  migrate_tools "${bin}" "${root}/scripts" ''
  migrate_tools "${bin}" "${root}/scripts" ''
  [[ $(readlink "${bin}/vpn-check") == hysteria-check ]]
  cmp -s "${root}/scripts/check-status.sh" "${bin}/hysteria-check"
  cmp -s "${root}/scripts/update-tools.sh" "${bin}/hysteria-update"
  valid_update_targets "${bin}/hysteria-check" "${bin}/vpn-check"
  migrate_tools "${bin}" "${root}/scripts" --rollback
  migrate_tools "${bin}" "${root}/scripts" --rollback
  for name in hysteria-check vpn-check hysteria-update; do
    same_entry "${bin}/${name}" "${bin}/original/${name}"
  done
  if [[ ${layout} == legacy ]]; then
    [[ $(mode_of "${bin}/vpn-check") == 750 ]]
  fi
  migrate_tools "${bin}" "${root}/scripts" ''
done
bin="${fixture}/unexpected"
mkdir -- "${bin}" "${fixture}/bad-source"
ln -s /ignored-target "${bin}/vpn-check"
if migrate_tools "${bin}" "${root}/scripts" ''; then exit 1; fi
[[ $(readlink "${bin}/vpn-check") == /ignored-target && ! -e ${bin}/.vps-proxy-toolkit-backup ]]
unlink "${bin}/vpn-check"
printf 'if then\n' >"${fixture}/bad-source/check-status.sh"
if migrate_tools "${bin}" "${fixture}/bad-source" ''; then exit 1; fi
[[ ! -e ${bin}/hysteria-check && ! -e ${bin}/.vps-proxy-toolkit-backup ]]
printf 'Maintenance migration, repeat execution, rollback, and overwrite protection passed.\n'
