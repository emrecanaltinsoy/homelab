#!/usr/bin/env bash
# Step 15 (Ansible): deploy the services in site.yml (Pulse on the pulse LXC, after step 14), then NPM on network
# and Gitea on gitea. Asks for the sudo password (-K).
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i "$REPO/ansible/inventory/$NODE.yml" ansible/site.yml -K
