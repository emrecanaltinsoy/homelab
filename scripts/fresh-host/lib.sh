#!/usr/bin/env bash
# Shared setup for the fresh-host scripts. Sourced by the numbered scripts, not run directly.
#
# Environment (all optional):
#   NODE        Proxmox node name. Selects infra/envs/<NODE>.tfvars (default pve)
#   PVE_HOST    SSH target for the Proxmox host. Default: root@ + pve_address from the tfvars
#   WORKSPACE   Tofu workspace (default = live node)  (default default)
#   FRESH_HOST  true on a new node, false on the live one (default false)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
NODE="${NODE:-pve}"
WORKSPACE="${WORKSPACE:-default}"
FRESH_HOST="${FRESH_HOST:-false}"
export SOPS_AGE_KEY_FILE="${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}"

die() { echo "error: $*" >&2; exit 1; }

need() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }

source "$REPO/scripts/node-values.sh"
PVE_HOST="${PVE_HOST:-root@$(node_tfvar pve_address)}"

# Load the Proxmox endpoint and token from infra/.env.sops into this shell. Values are never printed.
load_tofu_env() {
  set -a
  source <(sops --decrypt --input-type dotenv --output-type dotenv "$REPO/infra/.env.sops")
  set +a
}

# Node-specific Tofu variables: the node's tfvars file, plus the node name and fresh_host flag.
tofu_vars() { echo "-var-file=$(node_tfvars_file) -var pve_node=$NODE -var fresh_host=$FRESH_HOST"; }

pause() { read -rp "$1 [Enter to continue, Ctrl-C to stop] " _; }
