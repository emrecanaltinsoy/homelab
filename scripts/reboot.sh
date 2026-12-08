#!/usr/bin/env bash
# Reboot the named hosts after their updates: runs ansible/update.yml with update_reboot=true
# and --limit for those hosts. It upgrades apt first, then reboots a host only if it reports
# that a reboot is needed. Asks for the sudo password.
#
#   scripts/reboot.sh servarr
#   scripts/reboot.sh servarr media
#
# Servarr reboot takes every media stack down for a few minutes. Hosts that aren't in
# update.yml (homeassistant) are not handled here.
# NODE selects the inventory (default pve).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NODE="${NODE:-pve}"

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || $# -eq 0 ]]; then
  sed -n '2,11p' "$0"
  [ $# -eq 0 ] && exit 2
  exit 0
fi

limit="$(IFS=,; echo "$*")"

cd "$REPO"
exec ansible-playbook -i "ansible/inventory/$NODE.yml" ansible/update.yml -K \
  -e update_reboot=true --limit "$limit"
