#!/usr/bin/env bash
# Step 18 (Ansible): bootstrap the pulse and homarr containers (admin user). Run once, right after Tofu creates them and before steps 15 and 21.
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i "$REPO/ansible/inventory/$NODE.yml" ansible/lxc-bootstrap.yml -e ansible_user=root --limit pulse:homarr
