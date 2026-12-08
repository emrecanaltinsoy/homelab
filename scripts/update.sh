#!/usr/bin/env bash
# Update apt packages and Docker images (ansible/update.yml). Asks for the sudo password.
#
#   scripts/update.sh                   all hosts
#   scripts/update.sh --check           dry run (Docker pulls are skipped in check mode)
#   scripts/update.sh servarr network   only these hosts
#
# NODE selects the inventory (default pve). Reboots are not done here: see scripts/reboot.sh.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NODE="${NODE:-pve}"

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  sed -n '2,8p' "$0"
  exit 0
fi

check=()
hosts=()
for arg in "$@"; do
  case "$arg" in
    --check) check=(--check) ;;
    -*) echo "unknown option: $arg" >&2; exit 2 ;;
    *) hosts+=("$arg") ;;
  esac
done

limit=()
if [ "${#hosts[@]}" -gt 0 ]; then
  limit=(--limit "$(IFS=,; echo "${hosts[*]}")")
fi

cd "$REPO"
exec ansible-playbook -i "ansible/inventory/$NODE.yml" ansible/update.yml -K "${check[@]}" "${limit[@]}"
