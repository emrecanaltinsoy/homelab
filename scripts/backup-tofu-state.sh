#!/usr/bin/env bash
# Copy the OpenTofu state for infra/ to a folder outside the repo, with a timestamp.
# The state is the only record of what Tofu manages, and it's gitignored.
# Run after every `tofu apply`.
#
# Usage:
#   scripts/backup-tofu-state.sh
#   DEST=~/somewhere scripts/backup-tofu-state.sh
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
STATE="$REPO/infra/terraform.tfstate"
DEST="${DEST:-$HOME/Backups/homelab-tofu}"

[ -f "$STATE" ] || { echo "No state at $STATE" >&2; exit 1; }

mkdir -p "$DEST"
chmod 700 "$DEST"
OUT="$DEST/terraform.tfstate.$(date +%Y%m%d-%H%M%S)"
install -m 600 "$STATE" "$OUT"
echo "Saved $OUT"
