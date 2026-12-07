#!/usr/bin/env bash
# Step 19 (Ansible): install Homepage and write its config (machines and services from the
# inventory). Run last, after the services are up. Asks for the sudo password (-K).
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i "$REPO/ansible/inventory/$NODE.yml" ansible/homepage.yml -K
