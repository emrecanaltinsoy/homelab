#!/usr/bin/env bash
# Copy Proxmox backup archives from the PVE host to this machine.
# Pulls only vzdump archives (and their logs/notes); files already present are skipped.
#
# Usage:
#   scripts/pull-backups.sh                # defaults below
#   PVE_HOST=192.168.1.114 DEST=~/backups scripts/pull-backups.sh
#
# Requires rsync and SSH access to root@PVE_HOST (key or password).
set -euo pipefail

PVE_USER="${PVE_USER:-root}"
PVE_HOST="${PVE_HOST:-192.168.1.114}"
# Proxmox writes directory-storage backups to <path>/dump/
REMOTE_DIR="${REMOTE_DIR:-/vault/backups/dump/}"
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
