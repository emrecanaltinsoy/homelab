#!/usr/bin/env bash
# Step 7 (workstation): show what Tofu would create or change. On a new node, expect creates
# for containers, servarr, Home Assistant, the storages, and the backup job.
source "$(dirname "$0")/lib.sh"
need tofu
load_tofu_env
tofu -chdir="$REPO/infra" plan $(tofu_vars)
