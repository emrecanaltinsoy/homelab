#!/usr/bin/env bash
# Step 16 (servarr): set the qBittorrent password (on a fresh install the temporary one is in its logs).
source "$(dirname "$0")/lib.sh"
cd "$REPO"
NODE="$NODE" python3 scripts/set-qbittorrent-password.py
