#!/usr/bin/env bash
# Step 18 (Ansible): bootstrap the homepage container (admin user). Run once, right after Tofu creates it.
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i "$REPO/ansible/inventory/$NODE.yml" ansible/lxc-bootstrap.yml -e ansible_user=root --limit homepage
