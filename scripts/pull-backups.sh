#!/usr/bin/env bash
# Copy Proxmox backup archives from the PVE host to this machine.
# Pulls only vzdump archives (and their logs/notes); files already present are skipped.
#
# Usage:
#   NODE=pve scripts/pull-backups.sh       # NODE selects infra/envs/<NODE>.tfvars (default pve)
#   DEST=~/backups scripts/pull-backups.sh
#
# Overrides (optional): PVE_HOST (default: pve_address from the node's tfvars),
# REMOTE_DIR (default: backup_path from the Tofu outputs, plus /dump/).
# Requires rsync and SSH access to root@PVE_HOST (key or password).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NODE="${NODE:-pve}"
source "$REPO/scripts/node-values.sh"

PVE_USER="${PVE_USER:-root}"
PVE_HOST="${PVE_HOST:-$(node_tfvar pve_address)}"
# Proxmox writes directory-storage backups to <path>/dump/
REMOTE_DIR="${REMOTE_DIR:-$(tofu -chdir="$REPO/infra" output -raw backup_path)/dump/}"
DEST="${DEST:-$HOME/homelab-backups/vzdump}"

command -v rsync >/dev/null || { echo "rsync is required" >&2; exit 1; }

mkdir -p "$DEST"
chmod 700 "$DEST"

echo "Pulling ${PVE_USER}@${PVE_HOST}:${REMOTE_DIR} -> ${DEST}"
rsync -a --partial --human-readable --info=progress2,stats1 \
  --include='vzdump-*.vma.zst' \
  --include='vzdump-*.vma.zst.notes' \
  --include='vzdump-*.log' \
  --exclude='*' \
  "${PVE_USER}@${PVE_HOST}:${REMOTE_DIR}" "${DEST}/"

echo
echo "Local archives:"
ls -lh "$DEST"
