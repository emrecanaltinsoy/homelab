# TrueNAS

Back to [README](../README.md). Previous: [Setup](setup.md). The stacks themselves are deployed with [Deploy](deploy.md#truenas-stacks).

TrueNAS (25.10, `<truenas-ip>`) runs the arr stack, Plex, Jellyfin, Seerr, Maintainerr and Tailscale. It holds the media, so these apps don't read `/data` over the network. Pulse stays on servarr.

## Layout

| Dataset | Path | Used for |
|---------|------|----------|
| `media/data` | `/mnt/media/data` | Media (`downloads`, `movies`, `music`, `shows`). `/data` inside every stack. NFS export for the copy from pve |
| `apps` | `/mnt/apps/homelab` | Stack folders (`compose.yml`, `.env`, app configs) |
| `apps` | `/mnt/apps/home/emrecan` | Home directory of the Ansible user |

Keep `media/data` as one dataset. Sonarr and Radarr hardlink from `downloads` into the libraries, and hardlinks don't work across datasets.

## Setup (done)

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

## Copy the media (done)

Run on the pve host as root. The source is the media volume (`/vault/subvol-100-disk-0`). The NFS mount is at `/mnt/truenas-data`.

```bash
mkdir -p /mnt/truenas-data
mount -t nfs <truenas-ip>:/mnt/media/data /mnt/truenas-data
rsync -rltH --numeric-ids --info=progress2 /vault/subvol-100-disk-0/ /mnt/truenas-data/
```

- `-H` keeps hardlinks. Don't use `-A` or `-X`: NFS doesn't support them.
- The stacks kept running during the first pass. The final pass ran after the servarr stacks were stopped. Both dry runs (`-n`, with and without `--delete`) showed no changes except 11 empty directories on TrueNAS that the source doesn't have (Proxmox storage folders and older empty folders). They were left in place.

Check before cutover:

```bash
du -sh /vault/subvol-100-disk-0 /mnt/truenas-data
find /vault/subvol-100-disk-0 -type f | wc -l
find /mnt/truenas-data -type f | wc -l
```

The file counts should match, apart from files still being written by qBittorrent. The copy was checked: 469G apparent size and 972 files on both sides, and no hardlinks on either side (the apps copied on import). New imports on TrueNAS can hardlink, since `downloads` and the libraries are in one dataset.

## Stack preparation (done)

`ansible/truenas.yml` runs the `truenas_stacks` role. It prepares the stacks without starting them:

- Creates the stack folders under `/mnt/apps/homelab`, owned by 568.
- Copies the compose files from the repo.
- Writes each stack's `.env` from `media/*/.env.sops`, with `PUID=568`, `PGID=568` and `DATA_DIR=/mnt/media/data` set for TrueNAS.

```bash
ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K --check --diff   # preview
ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K                  # apply
```

The compose files use `${DATA_DIR:-/data}:/data`. On servarr the variable isn't set, so `/data` stays the default.

## Cutover (done)

The steps below are the ones that were run, in order. Each one was checked before the next. Keep this section for reference and the rollback.

1. Stop the Plex, Jellyfin and Seerr stacks on servarr, then the arr stack (Gluetun last). Pulse keeps running. Done with `docker compose stop` in each folder (stopped, not removed).
2. Run the final rsync pass from pve (same command as above). Check the counts again.
3. Copy the app configs from servarr (`/docker/homelab/media/arr`, `/docker/plex`, `/docker/jellyfin`) to `/mnt/apps/homelab/`. Then `sudo chown -R 568:568` on the copies.
4. Start the stacks with Ansible, one per run, checking each before the next:

   ```bash
   ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K -e truenas_start=arr
   ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K -e truenas_start=plex
   ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K -e truenas_start=jellyfin
   ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K -e truenas_start=maintainerr
   ```

   Maintainerr runs its deletion rules on a schedule, so it starts last, after Plex. The arr stack ran without Gluetun. Seerr needed `user: "${PUID}:${PGID}"` in its compose service, because its image's own user can't write the config folder on TrueNAS. Plex and Jellyfin use the iGPU: `/dev/dri` is mapped in their compose files, with `group_add` for the `video` (44) and `render` (107) groups. Check the group IDs with `ls -ln /dev/dri` on TrueNAS, since they can differ on other hardware.
5. Wire the apps on TrueNAS (Maintainerr to Plex, the arr apps to each other):

   ```bash
   ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K -e wire_apps=true
   ```

6. Repoint the consumers at TrueNAS:
   - **Seerr:** change the Plex and Jellyfin hosts in Seerr's settings from servarr to `<truenas-ip>`. Its Sonarr and Radarr connections use the `172.69.0.x` addresses, which still work on TrueNAS. Seerr keeps these in its own database, so this is a UI step.
   - **Homepage (LXC 107):** `ansible-playbook -i ansible/inventory/pve.yml -i ansible/inventory/truenas.yml ansible/homepage.yml -K`.
   - **NPM (LXC 101):** change the forward host of the proxy hosts that point at servarr to `<truenas-ip>`. NPM keeps its config in its own database, so this is a UI step.
   - **Jellyfin public URL:** `JELLYFIN_PublishedServerUrl` in `media/jellyfin/.env.sops` is set to `https://jellyfin.emrecanaltinsoy.com`. The Jellyfin UI's Published Server URI field is the one that applies, so check it under Dashboard → Networking. Local clients keep using the IP.
7. After the verification period, clean up:

## Fresh install

On an empty TrueNAS, run these in order. Each step is skipped where it's already done, and existing configs and data are never overwritten.

```bash
ANS="ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K"
$ANS                                  # folders, compose, .env, arr API keys for missing configs
$ANS -e truenas_start=arr             # start the arr stack (add -e vpn_enabled=true with Gluetun)
$ANS -e truenas_start=plex            # then sign in to Plex in the browser
$ANS -e truenas_start=jellyfin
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

## After cutover

- Done: the servarr `arr`, `plex` and `jellyfin` roles are deleted. `arr_keys` and `media_first_run` now run on TrueNAS (see [Fresh install](#fresh-install)). `ansible/site.yml` only has Pulse and Samba, and `ansible/update.yml` updates only Pulse on servarr. The TrueNAS stacks are updated by `update.yml` with the TrueNAS inventory.
- Remove the stopped containers on servarr: `docker compose down` in `/docker/homelab/media/arr`, `/docker/plex` and `/docker/jellyfin`.
- Done: the media LXC (100) and its `vault` volumes are removed. Tofu no longer manages it (the state entry was removed first, and the nightly backup job no longer includes it). The Samba secret was removed from the repo.
- Set up TrueNAS snapshots and replication for `media/data` and `apps`. Until then, the media has no backup.

Rollback before the cleanup: stop the TrueNAS stacks (`docker compose stop` in each folder under `/mnt/apps/homelab`), start the servarr stacks again, and point NPM, Seerr, Homepage and the Jellyfin URL back at servarr. The servarr configs are untouched until the cleanup.
