#!/usr/bin/env bash
# Step 9 (workstation): copy the Tofu state for this workspace outside the repo.
source "$(dirname "$0")/lib.sh"
"$REPO/scripts/backup-tofu-state.sh"
