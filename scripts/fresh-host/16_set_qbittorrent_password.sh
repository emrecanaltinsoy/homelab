#!/usr/bin/env bash
# Step 16 (TrueNAS): set the qBittorrent password (on a fresh install the temporary one is in its logs).
# Uses ansible/inventory/truenas.yml, or TRUENAS=user@address.
source "$(dirname "$0")/lib.sh"
cd "$REPO"
python3 scripts/set-qbittorrent-password.py
