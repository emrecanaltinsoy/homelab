#!/usr/bin/env bash
# Step 5 (workstation): initialise OpenTofu and its providers.
source "$(dirname "$0")/lib.sh"
tofu -chdir="$REPO/infra" init
