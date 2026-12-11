#!/usr/bin/env bash
# Step 17 (Ansible): wire the arr apps through their APIs (root folders, download clients, Prowlarr).
# Idempotent. Run after step 16 and the arr stack is up on TrueNAS (ansible/truenas.yml).
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i "$REPO/ansible/inventory/truenas.yml" ansible/truenas.yml -e wire_apps=true -K
