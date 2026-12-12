#!/usr/bin/env bash
# Step 20 (Ansible, TrueNAS): the arr, Plex, Jellyfin, Seerr and Maintainerr stacks on a fresh
# TrueNAS. Runs the sequence in docs/truenas.md (Fresh install), one stack at a time, and pauses
# after each one so you can check it. Asks for the sudo password (-K) on each run.
#
# Needs ansible/inventory/truenas.yml (see docs/truenas.md#setup-done).
# Set VPN=true to run the arr stack with Gluetun.
source "$(dirname "$0")/lib.sh"
cd "$REPO"

INVENTORY="$REPO/ansible/inventory/truenas.yml"
[[ -f "$INVENTORY" ]] || die "missing $INVENTORY (see docs/truenas.md#setup-done)"
ANS=(ansible-playbook -i "$INVENTORY" ansible/truenas.yml -K)
VPN_ARGS=()
[[ "${VPN:-false}" == "true" ]] && VPN_ARGS=(-e vpn_enabled=true)

echo "1/8 Prepare the stacks and seed missing arr configs"
"${ANS[@]}"

echo "2/8 Start the arr stack"
"${ANS[@]}" -e truenas_start=arr "${VPN_ARGS[@]}"
pause "Check qBittorrent, Sonarr and Radarr on TrueNAS."

echo "3/8 Start Plex"
"${ANS[@]}" -e truenas_start=plex
pause "Sign in to Plex in the browser (port 32400), then continue."

echo "4/8 Start Jellyfin"
"${ANS[@]}" -e truenas_start=jellyfin
pause "Check Jellyfin on port 8096."

echo "5/8 Jellyfin wizard, libraries and Seerr setup (fresh installs only)"
"${ANS[@]}" -e first_run=true
pause "Check Seerr on port 5055."

echo "6/8 Start Maintainerr"
"${ANS[@]}" -e truenas_start=maintainerr
pause "Check Maintainerr on port 6246. Its rules must still be 'Do nothing' until checked."

echo "7/8 Start Tailscale"
"${ANS[@]}" -e truenas_start=tailscale
pause "Sign in: run 'docker logs tailscale' on TrueNAS, open the login URL, and approve the node."

echo "8/8 Wire the apps (root folders, download clients, Maintainerr to Plex)"
pause "On a fresh install, set the qBittorrent password first (scripts/set-qbittorrent-password.py)."
"${ANS[@]}" -e wire_apps=true "${VPN_ARGS[@]}"
echo "Done. Check the apps, then run scripts/fresh-host/19_deploy_homepage.sh if you use Homepage."
