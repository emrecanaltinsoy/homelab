#!/usr/bin/env bash
# Copy the OpenTofu state for infra/ to a folder outside the repo, with a timestamp.
# The state is the only record of what Tofu manages, and it's gitignored.
# Uses the current workspace: "default" is the live node, and each new node has its own
# workspace (tofu -chdir=infra workspace new <node>). Run after every `tofu apply`.
#
# Usage:
#   scripts/backup-tofu-state.sh
#   DEST=~/somewhere scripts/backup-tofu-state.sh
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${DEST:-$HOME/Backups/homelab-tofu}"

WS="$(tofu -chdir="$REPO/infra" workspace show)"
if [ "$WS" = "default" ]; then
  STATE="$REPO/infra/terraform.tfstate"
else
  STATE="$REPO/infra/terraform.tfstate.d/$WS/terraform.tfstate"
fi

[ -f "$STATE" ] || { echo "No state for workspace '$WS' at $STATE" >&2; exit 1; }

mkdir -p "$DEST"
chmod 700 "$DEST"
OUT="$DEST/terraform.tfstate.${WS}.$(date +%Y%m%d-%H%M%S)"
install -m 600 "$STATE" "$OUT"
echo "Saved $OUT (workspace: $WS)"
