#!/usr/bin/env bash
# Step 13 (Ansible): bootstrap the new network container (creates the admin user). Run once,
# right after Tofu creates it. Connects as root with the key Tofu set.
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i "$REPO/ansible/inventory/$NODE.yml" ansible/lxc-bootstrap.yml -e ansible_user=root --limit network
