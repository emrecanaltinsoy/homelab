#!/usr/bin/env bash
# Per-node values from infra/envs/<node>.tfvars. Sourced by the scripts, not run directly.
# Needs REPO and NODE to be set by the caller.

node_tfvars_file() { echo "$REPO/infra/envs/$NODE.tfvars"; }

# node_tfvar <name>: the value of a string variable in the node's tfvars file.
node_tfvar() {
  local file value
  file="$(node_tfvars_file)"
  [ -f "$file" ] || { echo "error: missing $file (copy infra/envs/example.tfvars and fill it in)" >&2; exit 1; }
  value="$(sed -n "s/^$1[[:space:]]*=[[:space:]]*\"\(.*\)\"[[:space:]]*\$/\1/p" "$file" | head -n1)"
  [ -n "$value" ] || { echo "error: $1 is not set in $file" >&2; exit 1; }
  echo "$value"
}
