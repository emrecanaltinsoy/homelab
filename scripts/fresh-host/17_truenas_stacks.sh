#!/usr/bin/env bash
# Step 17 (Ansible, TrueNAS): the arr (with ChaptarrNG), Plex, Jellyfin, Audiobookshelf, Seerr and
# Maintainerr stacks on a fresh TrueNAS. Runs the sequence in docs/truenas.md (Fresh install), one
# stack at a time, and pauses after each one so you can check it. Asks for the sudo password (-K)
# on each run.
#
# Needs ansible/inventory/truenas.yml (see docs/truenas.md#setup).
# Set VPN=true to run the arr stack with Gluetun.
source "$(dirname "$0")/lib.sh"
cd "$REPO"

INVENTORY="$REPO/ansible/inventory/truenas.yml"
[[ -f "$INVENTORY" ]] || die "missing $INVENTORY (see docs/truenas.md#setup)"
ANS=(ansible-playbook -i "$INVENTORY" ansible/truenas.yml -K)
VPN_ARGS=()
[[ "${VPN:-false}" == "true" ]] && VPN_ARGS=(-e vpn_enabled=true)

echo "1/9 Prepare the stacks and seed missing arr configs"
"${ANS[@]}"

echo "2/9 Start the arr stack (includes ChaptarrNG)"
"${ANS[@]}" -e truenas_start=arr "${VPN_ARGS[@]}"
pause "Check qBittorrent, Sonarr, Radarr and ChaptarrNG (port 8789) on TrueNAS. Its config.xml must exist before the wiring (/mnt/apps/homelab/media/arr/chaptarrng/config.xml)."

echo "3/9 Start Plex"
"${ANS[@]}" -e truenas_start=plex
pause "Sign in to Plex in the browser (port 32400), then continue."

echo "4/9 Start Jellyfin"
"${ANS[@]}" -e truenas_start=jellyfin
pause "Check Jellyfin on port 8096."

echo "5/9 Start Audiobookshelf"
"${ANS[@]}" -e truenas_start=audiobookshelf
pause "Check Audiobookshelf on port 13378. Create the Audiobooks library at /audiobooks and sign in with the admin account from the setup wizard."

echo "6/9 Jellyfin wizard, libraries and Seerr setup (fresh installs only)"
"${ANS[@]}" -e first_run=true
pause "Check Seerr on port 5055."

echo "7/9 Start Maintainerr"
"${ANS[@]}" -e truenas_start=maintainerr
pause "Check Maintainerr on port 6246. Its rules must still be 'Do nothing' until checked."

echo "8/9 Start Tailscale"
"${ANS[@]}" -e truenas_start=tailscale
pause "Sign in: run 'docker logs tailscale' on TrueNAS, open the login URL, and approve the node."

echo "9/9 Wire the apps (qBittorrent client, Prowlarr applications, Maintainerr to Plex)"
pause "Before the wiring: set the qBittorrent password (scripts/set-qbittorrent-password.py). In ChaptarrNG, complete the setup with the token in /mnt/apps/homelab/media/arr/chaptarrng/setup-token, then add the root folders /data/audiobooks and /data/ebooks in its settings. The wiring skips root folders that already exist."
"${ANS[@]}" -e wire_apps=true "${VPN_ARGS[@]}"
echo "Done. Check the apps. Homarr is deployed separately (scripts/fresh-host/18_deploy_homarr.sh)."
