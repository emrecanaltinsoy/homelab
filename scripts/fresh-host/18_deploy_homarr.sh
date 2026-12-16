#!/usr/bin/env bash
# Step 18 (Ansible): deploy the Homarr dashboard (homarr LXC). Run after step 14 (the container
# bootstrap). Its secret key comes from apps.env.sops (HOMARR_SECRET_ENCRYPTION_KEY). Asks for the sudo password (-K).
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i "$REPO/ansible/inventory/$NODE.yml" ansible/homarr.yml -K
