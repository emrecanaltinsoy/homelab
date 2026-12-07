#!/usr/bin/env bash
# Step 4 (Proxmox host, via Ansible): download the Home Assistant OS image and decompress it
# into the import storage. Skips the download if the image is already there.
source "$(dirname "$0")/lib.sh"
cd "$REPO"
ansible-playbook -i "$REPO/ansible/inventory/$NODE.yml" ansible/pve-haos.yml
