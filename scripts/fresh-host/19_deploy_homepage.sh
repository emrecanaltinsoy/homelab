#!/usr/bin/env bash
# Step 19 (Ansible): install Homepage and write its config (machines and services from the
# inventory). Run last, after the services are up. Reads the app keys from TrueNAS, so it needs
# the TrueNAS inventory too. Asks for the sudo password (-K).
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i "$REPO/ansible/inventory/$NODE.yml" -i "$REPO/ansible/inventory/truenas.yml" ansible/homepage.yml -K
