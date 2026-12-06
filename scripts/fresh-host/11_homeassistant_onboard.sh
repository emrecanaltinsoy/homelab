#!/usr/bin/env bash
# Step 11 (Ansible): finish Home Assistant onboarding on a new VM (creates the owner from sops).
# Skips everything on an existing VM. Needs the VM running and its address in ansible/inventory.yml.
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i ansible/inventory.yml ansible/homeassistant.yml
