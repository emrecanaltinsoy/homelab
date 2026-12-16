# TrueNAS

Back to [README](../README.md). Previous: [Setup](setup.md). The stacks themselves are deployed with [Deploy](deploy.md#truenas-stacks).

TrueNAS (25.10, `<truenas-ip>`) runs the arr stack, Plex, Jellyfin, Seerr, Maintainerr and Tailscale. It holds the media, so these apps don't read `/data` over the network. Pulse runs on its own LXC.

## Layout

| Dataset | Path | Used for |
|---------|------|----------|
| `media/data` | `/mnt/media/data` | Media (`downloads`, `movies`, `music`, `shows`, `audiobooks`). `/data` inside every stack. NFS export |
| `apps` | `/mnt/apps/homelab` | Stack folders (`compose.yml`, `.env`, app configs) |
| `apps` | `/mnt/apps/home/emrecan` | Home directory of the Ansible user |

Keep `media/data` as one dataset. Sonarr and Radarr hardlink from `downloads` into the libraries, and hardlinks don't work across datasets.

## Setup

1. **Datasets:** `media` (with child `data`) and `apps` on the pool. Both unencrypted.
2. **NFS export** for `/mnt/media/data`: maps all users to `apps` (UID/GID 568). Restricted to the LAN. Containers run as 568, so files written over NFS match.
3. **Ansible user `emrecan`:** Full Admin, SSH access, the workstation's SSH public key. Home directory `/mnt/apps/home/emrecan` (TrueNAS only allows a path on a pool). Sudo commands set to allow all, with password.
   - Password login over SSH is off. The account keeps a password for the web UI and for `sudo`.
4. **SSH service:** running and set to start automatically.
5. **Docker:** `docker compose` v2 is available over SSH. Only the default networks exist, so `172.69.0.0/24` is free for the arr stack.
6. **Workstation:** check the new host key fingerprint on TrueNAS (`ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`), then clear the old one with `ssh-keygen -R <truenas-ip>`.
7. **Ansible inventory:** `ansible/inventory/truenas.yml` (gitignored, so it isn't in git):

   ```yaml
   all:
     hosts:
       truenas:
         ansible_host: <truenas-ip>
         ansible_user: emrecan
         ansible_python_interpreter: /usr/bin/python3
   ```

   Check it with `ansible -i ansible/inventory/truenas.yml truenas -m ping -b -K`.

## Stack preparation

`ansible/truenas.yml` runs the `truenas_stacks` role. It prepares the stacks without starting them:

- Creates the stack folders under `/mnt/apps/homelab`, owned by 568.
- Copies the compose files from the repo.
- Writes each stack's `.env` from `media/*/.env.sops`, with `PUID=568`, `PGID=568` and `DATA_DIR=/mnt/media/data` set for TrueNAS.

```bash
ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K --check --diff   # preview
ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K                  # apply
```

The compose files use `${DATA_DIR:-/data}:/data`. TrueNAS sets `DATA_DIR=/mnt/media/data` in each stack's `.env`.

## Stack notes

- **Seerr:** needs `user: "${PUID}:${PGID}"` in its compose service, because its image's own user can't write the config folder on TrueNAS.
- **Plex and Jellyfin:** use the iGPU. `/dev/dri` is mapped in their compose files, with `group_add` for the `video` (44) and `render` (107) groups. Check the group IDs with `ls -ln /dev/dri` on TrueNAS, since they can differ on other hardware.
- **Maintainerr:** runs its deletion rules on a schedule, so start it after Plex.
- **Jellyfin public URL:** `JELLYFIN_PublishedServerUrl` in `media/jellyfin/.env.sops` is set to `https://jellyfin.emrecanaltinsoy.com`. The Jellyfin UI's Published Server URI field is the one that applies (Dashboard → Networking). Local clients keep using the IP.
- **ChaptarrNG:** beta, with the image `ghcr.io/snapetech-org/chaptarrng:latest`. Its config is `/mnt/apps/homelab/media/arr/chaptarrng`. It starts with the arr stack and must be up before the wiring. See [Apps](apps.md#chaptarrng-arr-stack).
- **Audiobookshelf:** its own stack in `/mnt/apps/homelab/audiobookshelf`, port 13378. The library folder is `/mnt/media/data/audiobooks`. See [Apps](apps.md#audiobookshelf).
- **NPM:** its proxy hosts point at TrueNAS for the media apps.

## Fresh install

On an empty TrueNAS, run these in order. Each step is skipped where it's already done, and existing configs and data are never overwritten.

```bash
ANS="ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K"
$ANS                                  # folders, compose, .env, arr API keys for missing configs
$ANS -e truenas_start=arr             # start the arr stack (add -e vpn_enabled=true with Gluetun)
$ANS -e truenas_start=plex            # then sign in to Plex in the browser
$ANS -e truenas_start=jellyfin
$ANS -e truenas_start=audiobookshelf  # then create the Audiobooks library at /audiobooks
$ANS -e first_run=true                # Jellyfin wizard, libraries, Seerr setup
$ANS -e truenas_start=maintainerr
$ANS -e truenas_start=tailscale       # then sign in by hand, see Tailscale below
$ANS -e wire_apps=true                # root folders, download clients, Maintainerr to Plex
```

The qBittorrent password is set separately with `scripts/set-qbittorrent-password.py` before the wiring (see [Apps](apps.md#changing-the-qbittorrent-password)). Plex needs its sign-in done by hand.

The same sequence is in `scripts/fresh-host/20_truenas_stacks.sh`. It pauses after each stack so you can check it before the next one. Set `VPN=true` to use Gluetun.

## Tailscale

The `tailscale/compose.yml` stack runs Tailscale with host networking, so TrueNAS is the tailnet node (no routes advertised). State lives in `/mnt/apps/homelab/tailscale/tailscale`, so it survives restarts and is covered by the apps snapshots. Ansible never handles the auth key.

Order:

1. **Check the tun device:** `ls -l /dev/net/tun` on TrueNAS. The stack won't start without it.
2. **Start the stack (Ansible):** `ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K -e truenas_start=tailscale`. The fresh-install script runs this as step 7.
3. **Sign in (manual):** `docker logs tailscale` on TrueNAS, open the login URL, and approve the `truenas` machine. Turn off key expiry for it in the admin console if you don't want to sign in again.
4. **Use it:** the TrueNAS apps are reachable on the node's tailnet address (`100.x.x.x`), for example `http://100.x.x.x:8096`. No subnet route is needed for that.

The TrueNAS built-in Tailscale app is not used. Don't enable it too, since it would be a second node for the same box.

## Backups

- Set up TrueNAS snapshots and replication for `media/data` and `apps`. Until then, the media has no backup.

