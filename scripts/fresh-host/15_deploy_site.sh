#!/usr/bin/env bash
# Step 15 (Ansible): deploy every service: servarr stacks, Samba on media, NPM on network,
# Gitea on gitea. Asks for the sudo password (-K).
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i "$REPO/ansible/inventory/$NODE.yml" ansible/site.yml -K
