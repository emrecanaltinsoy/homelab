#!/usr/bin/env bash
# Step 2 (Proxmox host): create the Tofu user, the TofuHomelab role, and the API token.
# The token secret is printed once. Copy it into infra/.env.sops (PROXMOX_VE_API_TOKEN) with
# step 3 in mind. If the token already exists, this step does nothing (the secret can't be shown again).
source "$(dirname "$0")/lib.sh"
need ssh
ssh "$PVE_HOST" 'bash -s' <<'REMOTE'
set -euo pipefail
if pveum user token list tofu@pve 2>/dev/null | grep -q iac; then
  echo "token tofu@pve!iac already exists, nothing to do"
  exit 0
fi
pveum user list | grep -q 'tofu@pve' || pveum user add tofu@pve --comment "OpenTofu IaC"
pveum aclmod / -user tofu@pve -role PVEVMAdmin
pveum aclmod / -user tofu@pve -role PVEDatastoreAdmin
pveum aclmod / -user tofu@pve -role PVESDNUser
pveum role list | grep -q TofuHomelab || pveum role add TofuHomelab -privs "VM.Allocate VM.Audit VM.Clone VM.Config.CDROM VM.Config.CPU VM.Config.Cloudinit VM.Config.Disk VM.Config.HWType VM.Config.Memory VM.Config.Network VM.Config.Options VM.Monitor VM.PowerMgmt Datastore.Allocate Datastore.AllocateSpace Datastore.AllocateTemplate Datastore.Audit SDN.Use SDN.Audit Sys.Audit Sys.Modify"
pveum aclmod / -token "tofu@pve!iac" -role TofuHomelab
pveum user token add tofu@pve iac --privsep 1 --comment "homelab"
REMOTE
echo "If a new token was printed above, put it in infra/.env.sops as PROXMOX_VE_API_TOKEN=tofu@pve!iac=<secret>"
