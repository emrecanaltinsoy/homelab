#!/usr/bin/env bash
# Step 6 (workstation): select the Tofu workspace. "default" is the live node. A new node gets
# its own workspace, so its plan doesn't read the live node's state. Use WORKSPACE=<node>.
source "$(dirname "$0")/lib.sh"
if [ "$WORKSPACE" = "default" ]; then
  tofu -chdir="$REPO/infra" workspace select default
else
  tofu -chdir="$REPO/infra" workspace select "$WORKSPACE" 2>/dev/null || tofu -chdir="$REPO/infra" workspace new "$WORKSPACE"
fi
tofu -chdir="$REPO/infra" workspace show
