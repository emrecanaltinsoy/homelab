#!/usr/bin/env bash
# Step 3 (workstation): check the tools, the age key, the SSH access to the Proxmox host, and
# that the secrets decrypt. Prints key names only, never values.
source "$(dirname "$0")/lib.sh"
for c in tofu ansible-playbook ansible-inventory sops python3 ssh; do need "$c"; echo "ok: $c"; done
[ -f "$SOPS_AGE_KEY_FILE" ] || die "age key not found at $SOPS_AGE_KEY_FILE"
echo "ok: age key"
ssh -o BatchMode=yes -o ConnectTimeout=10 "$PVE_HOST" true || die "no SSH access to $PVE_HOST (run ssh-copy-id)"
echo "ok: SSH to $PVE_HOST"
ENV_NAMES="$(sops --decrypt --input-type dotenv --output-type dotenv "$REPO/infra/.env.sops" | cut -d= -f1)"
for k in PROXMOX_VE_ENDPOINT PROXMOX_VE_API_TOKEN TF_VAR_admin_password; do
  grep -qx "$k" <<<"$ENV_NAMES" || die "$k missing from infra/.env.sops"
  echo "ok: $k set"
done
[ -f "$(node_tfvars_file)" ] && echo "ok: node values ($NODE)" || die "missing $(node_tfvars_file), copy infra/envs/example.tfvars"
