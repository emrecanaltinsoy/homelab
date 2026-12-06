#!/usr/bin/env bash
# Step 8 (workstation): create what's missing. Tofu downloads the Ubuntu cloud image and the
# Debian template itself, and starts the new guests. Asks for confirmation.
source "$(dirname "$0")/lib.sh"
need tofu
load_tofu_env
tofu -chdir="$REPO/infra" apply $(tofu_vars)
