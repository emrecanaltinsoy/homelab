#!/usr/bin/env bash
# Step 0 (workstation): check that the tools every other script needs are installed, and that
# the SSH key and age key exist. Installs nothing. Stops at the first missing item, so fix it
# and run it again.
source "$(dirname "$0")/lib.sh"

missing=0
check_cmd() {
  if command -v "$1" >/dev/null 2>&1; then
    printf '  ok       %-20s %s\n' "$1" "$("$1" $2 2>&1 | head -1)"
  else
    printf '  MISSING  %-20s %s\n' "$1" "$3"
    missing=1
  fi
}

echo "Tools:"
check_cmd tofu "version" "https://opentofu.org/docs/intro/install/"
check_cmd ansible-playbook "--version" "pip/uv install ansible-core, or your package manager"
check_cmd ansible-inventory "--version" "installed with ansible-core"
check_cmd sops "--version" "https://github.com/getsops/sops/releases"
check_cmd python3 "--version" "your package manager"
check_cmd ssh "-V" "OpenSSH client"
check_cmd curl "--version" "your package manager"
check_cmd openssl "version" "your package manager (used to generate secrets)"

echo "Keys:"
if [ -f "$HOME/.ssh/id_ed25519.pub" ]; then
  echo "  ok       SSH public key       ~/.ssh/id_ed25519.pub"
else
  echo "  MISSING  SSH public key       create one with: ssh-keygen -t ed25519"
  missing=1
fi
if [ -f "$SOPS_AGE_KEY_FILE" ]; then
  echo "  ok       age key              $SOPS_AGE_KEY_FILE"
else
  echo "  MISSING  age key              restore it from the password manager to $SOPS_AGE_KEY_FILE"
  missing=1
fi

echo "Repo:"
for f in infra/.env.sops "infra/envs/${NODE:-pve}.tfvars" ansible/secrets/homeassistant.env.sops; do
  if [ -f "$REPO/$f" ]; then echo "  ok       $f"; else echo "  MISSING  $f"; missing=1; fi
done

if [ "$missing" -ne 0 ]; then
  die "fix the items marked MISSING, then run this step again"
fi
echo "All prerequisites are present."
