#!/usr/bin/env bash
# Step 1 (Proxmox host): create the ZFS dataset behind the vault-backups storage.
# Tofu can't create it. Idempotent. The dataset is backup_path from infra/envs/<node>.tfvars
# without the leading slash (/vault/backups -> vault/backups). Override with BACKUP_DATASET.
source "$(dirname "$0")/lib.sh"
need ssh
DATASET="${BACKUP_DATASET:-$(node_tfvar backup_path | sed 's#^/##')}"
ssh "$PVE_HOST" "if zfs list -H -o name '$DATASET' >/dev/null 2>&1; then echo 'exists: $DATASET'; else zfs create '$DATASET' && echo 'created: $DATASET'; fi"
