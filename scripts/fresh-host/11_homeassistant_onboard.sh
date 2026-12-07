#!/usr/bin/env bash
# Step 11 (Ansible): finish Home Assistant onboarding on a new VM (creates the owner from sops).
# Skips everything on an existing VM. Needs the VM running and its address in the node inventory (ansible/inventory/<node>.yml).
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i "$REPO/ansible/inventory/$NODE.yml" ansible/homeassistant.yml
