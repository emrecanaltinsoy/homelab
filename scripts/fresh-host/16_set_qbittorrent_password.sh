#!/usr/bin/env bash
# Step 16 (servarr): set the qBittorrent password (on a fresh install the temporary one is in its logs).
source "$(dirname "$0")/lib.sh"
cd "$REPO"
SERVARR="${SERVARR:-emrecan@192.168.1.130}" python3 scripts/set-qbittorrent-password.py
