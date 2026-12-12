#!/usr/bin/env bash
# Step 10 (manual, Proxmox UI as root@pam): steps the API token can't do. Waits for you to finish.
source "$(dirname "$0")/lib.sh"
cat <<'MSG'
Do these in the Proxmox UI (Hardware tab), as root@pam:
  1. Servarr (VM 104): Add PCI Device, 0000:00:02 (iGPU). Then start it.
  2. Home Assistant (VM 105): Add USB Device, 10c4:ea60 (Zigbee stick). Only if the stick is plugged in.
  3. Restore data from backup, if you have it: gitea, NPM, Home Assistant. The media is on TrueNAS, see docs/truenas.md.
     This isn't automated (see docs/backup-recovery.md).
MSG
pause "Done with the steps above?"
