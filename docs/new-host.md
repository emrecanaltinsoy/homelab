# New host

Back to [README](../README.md). Previous: [Apps](apps.md).

Use this when moving to a new network, a new Proxmox node, or a new machine. Each value is set in one place, and the table says where.

| What | Where | Current value | Notes |
|------|-------|---------------|-------|
| Host IPs | `ansible/inventory.yml` | servarr `192.168.1.130`, media `192.168.1.129` | The router reserves these for the MACs below. |
| Admin user name and SSH key | `ansible/group_vars/all.yml` (`admin_user`), `infra/variables.tf` (`admin_user`) | `emrecan`, `~/.ssh/id_ed25519.pub` | Keep the two `admin_user` values equal. Run `ssh-copy-id` for each host first. |
| LAN allowed to use Samba | `ansible/group_vars/all.yml` | `192.168.1.0/24` | |
| Samba share and mount | `ansible/group_vars/all.yml` | share `data`, mount `/data` | UID/GID 1000 must match the owner of the share. |
| Samba password | `ansible/secrets/smb.env.sops` | sops | |
| Proxmox node, bridge, storages | `infra/variables.tf` | node `pve`, bridge `vmbr0`, `local-lvm`, `vault`, `vault-backups` | Defaults match this host. |
| VM and container IDs, MACs | `infra/variables.tf`, `infra/{media,network,gitea,servarr,homeassistant}.tf` | servarr 104 (`BC:24:11:83:2B:A4`), media 100 (`BC:24:11:33:9C:59`), network 101 (`BC:24:11:75:99:D3`), gitea 103 (`BC:24:11:E9:BD:42`), homeassistant 105 (`02:29:AE:FD:AB:22`) | A new MAC means a new DHCP reservation. Guests 101, 103, 105 are in `infra/guests.tf`. |
| Fresh host | `infra/variables.tf` (`fresh_host`) | `false` | Set `true` on a new node. Skips live-only imports and creates new data volumes on `vault`. See [Proxmox](infra.md#fresh-host). |
| Backup target | `infra/variables.tf`, `infra/backups.tf` | `/vault/backups`, guests 100, 101, 103, 104, 105 | Guest IDs are in `backups.tf`. |
| Proxmox API endpoint and token | `infra/.env.sops` | sops | Create the token on the new node with the `TofuHomelab` role (see [Proxmox](infra.md#the-api-token)). |
| Ubuntu cloud image | `infra/test-vm.tf` | Ubuntu 24.04 cloud image URL | Used to build servarr. |
| Media LXC template | `infra/media-template.tf` | Debian 12 template, `debian-12-standard_12.12-1` | Used to build the media LXC. Check the version on `download.proxmox.com` before changing it. |
| Backup pull script | `scripts/pull-backups.sh` | `root@192.168.1.114`, `/vault/backups/dump/` | Override with `PVE_HOST`, `REMOTE_DIR`, `DEST`. |
| Tofu state backup | `scripts/backup-tofu-state.sh` | `~/Backups/homelab-tofu` | Override with `DEST`. Run after every apply. |
| Password script | `scripts/set-qbittorrent-password.py` | `emrecan@192.168.1.130` | Override with `SERVARR`. |
| iGPU | VM 104 (manual) | `0000:00:02` | Add as `root@pam`; the API token can't set it. |
| Jellyfin public URL | `media/jellyfin/.env.sops` | `http://10.0.0.121` | Set to the address clients use. |
| Time zone, UID/GID | `.env.sops` files | `Europe/Madrid`, 1000 | Set `TZ`, `PUID`, `PGID` in each `.env`. |
| Docker network | `media/arr/compose.yml` | `172.69.0.0/24` | Only change if it clashes with your network. |
| VPN | `media/arr/.env.sops` | empty (VPN off) | Fill in WireGuard values and set `-e vpn_enabled=true`. |
| App data paths | `ansible/roles/*/vars/main.yml` | `/docker/homelab/...`, `/docker/plex`, `/docker/jellyfin` | Only change if the data lives elsewhere. |

After changing values, check with `ansible-playbook ... --check --diff -K` and `tofu -chdir=infra plan`.

## Order for a new host

1. Set the Proxmox node values and create the API token ([Proxmox](infra.md)).
2. Create the ZFS datasets and volumes on the host ([Proxmox host prerequisites](infra.md#proxmox-host-prerequisites)). Then create or import the VMs and containers with `tofu apply`. On a new node, set `fresh_host=true` (see [Proxmox](infra.md#fresh-host)). Then run `lxc-bootstrap.yml` for each new container.
3. Set the host IPs and the MAC reservations on the router.
4. `ssh-copy-id` to each host.
5. Bootstrap and deploy, then the qBittorrent password and the wiring ([Apps](apps.md#rebuild-order)).
6. Restore data from a backup if you have one ([Backup and recovery](backup-recovery.md#restore-the-vm-from-backup)).
7. Do the manual steps ([Apps](apps.md#manual-steps)).

## Rebuild test

Run on the test VM (`servarr-rebuild`, VM 204) with the same spec and MAC as servarr. Result of the first run:

- [x] Create the VM from the cloud image (`tofu apply` in a scratch state, VM 204)
- [x] Bootstrap: packages, Docker, `/docker`, `/data` mount point, `/data` automount, the CIFS mount
- [x] Stacks start: pulse, hermes (dashboard), arr, plex, jellyfin, samba is on the media LXC (unchanged)
- [x] Arr `config.xml` seeded: Sonarr, Radarr, Lidarr, and Prowlarr return 200 with the seeded keys
- [x] Bazarr `config.yaml` seeded: the seeded key returns 200, and no key returns 401
- [x] qBittorrent password set with `scripts/set-qbittorrent-password.py` (temporary password path)
- [x] Wiring: root folders, qBittorrent clients, Prowlarr links (`-e wire_apps=true`)
- [ ] Hermes Copilot login (manual)
- [ ] Plex claim and libraries (manual; needs the iGPU passthrough, which was added by hand)
- [ ] Jellyfin admin and libraries (`media_first_run`, tested on throwaway containers before the live run)
- [ ] Seerr setup (`media_first_run`; a config folder owned by root had to be fixed)

Full servarr rebuild (Dec 5), from scratch on a new VM (204) with the iGPU added by hand. The live servarr was stopped during the test:

- [x] Tofu creates the VM from the cloud image (`tofu apply` in a scratch state, stopped, then the PCI device added in the UI)
- [x] `site.yml --limit servarr`: all stacks up, `/dev/dri` present, Jellyfin libraries and Seerr set up by `media_first_run`
- [x] `wire_apps=true`, after `scripts/set-qbittorrent-password.py`

Versions in this run: Jellyfin 12.4.0 (live host runs 10.10.7). See [Apps](apps.md#tested-versions).

Gotchas from the run:

- Run the qBittorrent password script before the wiring. Without it the wiring fails at the first qBittorrent step (401).
- Registry rate limits (`lscr.io`) can stop the first image pull on a new VM. Wait a few minutes and rerun. The playbook is idempotent.
- The password script re-encrypts `ansible/secrets/apps.env.sops`. On a test host, don't commit that change, because the file also holds the live host's password.

Media LXC create test (Dec 5), on a scratch container (150) with its own `/data` volume. The container and its volume were removed afterwards:

- [x] Create from the Debian 12 template, with `/data` allocated by the `vault` storage ID
- [x] `lxc-bootstrap.yml`: user `emrecan` (UID/GID 1000), sudo, SSH key; a second run changes nothing
- [x] `samba` role as root: `smbd` and `nmbd` active, `testparm` passes, login works, a wrong password is rejected, write access on `/data`; a second run changes nothing
- [x] Fix found by the test: the new volume's top level was root-owned, so the share was read-only. The role now sets it to the admin user

Fixes found by the test, all in the repo now:

- `/docker` is created by the bootstrap, owned by the admin user
- `/data` mount point is created before its fstab entry, and the automount is started explicitly
- The CIFS `utf8` charset comes from `linux-modules-extra` for the running kernel. It's installed by the bootstrap, but a kernel upgrade needs it reinstalled
- The bootstrap reconnects after the docker group change, so the session can use Docker
- Containers that bind `/data` started before the mount was ready and kept a stale view. Restart them after the mount is active
- Plex and Jellyfin check for `/dev/dri` before starting, so a missing iGPU gives a clear error
- Seerr's config folder and the other app folders are created with the admin user as owner
- Lidarr's root folder needs a name and the Standard profile IDs
- NZBGet was removed from the stack (not used)
