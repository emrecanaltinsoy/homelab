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

Placeholders are in `<angle brackets>`. Examples in parentheses assume the new node is `pve2` with a ZFS pool named `tank`. Run the commands in order. Each step depends on the one before.

**On the new Proxmox node (root shell)**

```bash
# 1. Backup dataset (the backup storage in infra/storage.tf expects vault/backups; use your pool, e.g. tank/backups, and match backup_path)
zfs create <pool>/backups

# 2. API user and token for Tofu (see infra.md, "The API token", for the full list)
pveum user add tofu@pve --comment "OpenTofu IaC"
pveum aclmod / -user tofu@pve -role PVEVMAdmin
pveum aclmod / -user tofu@pve -role PVEDatastoreAdmin
pveum aclmod / -user tofu@pve -role PVESDNUser
pveum role add TofuHomelab -privs "VM.Allocate VM.Audit VM.Clone VM.Config.CDROM VM.Config.CPU VM.Config.Cloudinit VM.Config.Disk VM.Config.HWType VM.Config.Memory VM.Config.Network VM.Config.Options VM.Monitor VM.PowerMgmt Datastore.Allocate Datastore.AllocateSpace Datastore.AllocateTemplate Datastore.Audit SDN.Use SDN.Audit Sys.Audit Sys.Modify"
pveum aclmod / -token "tofu@pve!iac" -role TofuHomelab
pveum user token add tofu@pve iac --privsep 1 --comment "homelab"   # prints the secret once
```

**On your workstation**

```bash
cd ~/Projects/homelab
export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt

# 3. Put the endpoint, token, and admin password in infra/.env.sops (sops edits in place)
sops --input-type dotenv --output-type dotenv infra/.env.sops
#   PROXMOX_VE_ENDPOINT=https://<node-ip>:8006/
#   PROXMOX_VE_API_TOKEN=tofu@pve!iac=<secret>
#   TF_VAR_admin_password=<admin password>

# 4. Load the env (see infra.md, "Running it"), then use a separate state for this node
set -a; source <(sops --decrypt --input-type dotenv --output-type dotenv infra/.env.sops); set +a
tofu -chdir=infra workspace new <node-name>
tofu -chdir=infra workspace select <node-name>

# 5. Check the plan. Set the node name, and any storages or bridges that differ, in infra/variables.tf or with -var.
tofu -chdir=infra plan -var 'pve_node=<node-name>' -var 'fresh_host=true'

# 6. Create what's missing: containers from the template, servarr from the cloud image, storages, and the backup job
tofu -chdir=infra apply -var 'pve_node=<node-name>' -var 'fresh_host=true'

# 7. Save this node's state outside the repo
scripts/backup-tofu-state.sh
```

**Manual, in the Proxmox UI (as root@pam)**

8. **Servarr (VM 104):** Hardware, Add, PCI Device, `0000:00:02`. Then start it.
9. **Home Assistant (VM 105):** Hardware, Add, USB Device, `10c4:ea60`. The VM comes from Tofu and the HAOS image, then the first run and the SSH add-on are set up as in [Home Assistant from scratch](infra.md#home-assistant-from-scratch).

**Users on the new containers**

10. Update the `ansible_host` values in `ansible/inventory.yml` if the new node uses different addresses. Then bootstrap each new container (the root key comes from Tofu):
    ```bash
    ansible-playbook -i ansible/inventory.yml ansible/lxc-bootstrap.yml -e ansible_user=root --limit media
    ansible-playbook -i ansible/inventory.yml ansible/lxc-bootstrap.yml -e ansible_user=root --limit network
    ansible-playbook -i ansible/inventory.yml ansible/lxc-bootstrap.yml -e ansible_user=root --limit gitea
    ```

**Services**

11. Deploy servarr, Samba on media, and NPM on network. NPM's Cloudflare token comes from sops (`CLOUDFLARE_API_TOKEN`), so no manual step. It asks for the sudo password:
    ```bash
    ansible-playbook -i ansible/inventory.yml ansible/site.yml -K
    ```
12. Restore the data from backup. It isn't automated: the media share, gitea's repositories and database, the NPM database, and Home Assistant. Gitea's `site.yml` play installs it fresh if the data isn't restored.
13. Set the qBittorrent password. On a fresh install, the temporary one is in its logs:
    ```bash
    SERVARR=emrecan@<servarr-ip> scripts/set-qbittorrent-password.py
    ```
14. Wire the arr apps:
    ```bash
    ansible-playbook -i ansible/inventory.yml ansible/site.yml --limit servarr -e wire_apps=true -K
    ```
15. Do the manual steps in [Apps](apps.md#manual-steps).

**Caveats**
- The `fresh_host` path hasn't run end to end on a new node. Expect at least one fix on the first run.
- Each host's router reservation has to match `ansible/inventory.yml`, or the addresses won't line up.
- The live node's addresses and MACs are in `infra/variables.tf` and `ansible/inventory.yml`. A new node on the same network needs different ones, or the live hosts must be off.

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
