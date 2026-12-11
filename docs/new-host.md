# New host

Back to [README](../README.md). Previous: [Apps](apps.md).

In these docs, `<pve-ip>`, `<servarr-ip>`, `<media-ip>`, `<network-ip>`, `<gitea-ip>`, `<homepage-ip>`, and `<homeassistant-ip>` are the values in the node's `infra/envs/<node>.tfvars` (the live node's values are in `infra/envs/pve.tfvars`, which is gitignored).

Use this when moving to a new network, a new Proxmox node, or a new machine. Each value is set in one place, and the table says where.

| What | Where | Live value | Notes |
|------|-------|------------|-------|
| Node values: Proxmox address, guest IPs, backup path and job ID | `infra/envs/<node>.tfvars` (gitignored) | `infra/envs/pve.tfvars` (live node, local copy) | Copy `infra/envs/example.tfvars`. Not in git, so copy it to a new workstation by hand. |
| Ansible inventory | `ansible/inventory/<node>.yml` (generated, gitignored) | `ansible/inventory/pve.yml` | Run `python3 scripts/gen-inventory.py <node>` after `tofu apply`. Do not edit it by hand. |
| MACs | PVE assigns them (not in code) | `tofu -chdir=infra output guests` | Reserve each guest's IP on the router for its MAC from this output. A new MAC means a new reservation. |
| Admin user name and SSH key | `ansible/group_vars/all.yml` (`admin_user`), `infra/variables.tf` (`admin_user`) | `emrecan`, `~/.ssh/id_ed25519.pub` | Keep the two `admin_user` values equal. Run `ssh-copy-id` for each host first. |
| Time zone | `ansible/group_vars/all.yml` (`timezone`) | `Europe/Madrid` | Ansible sets `TZ` for the arr, Plex, and Jellyfin stacks. The `.env` files keep their own value, but it's overridden. |
| LAN allowed to use Samba | `ansible/group_vars/all.yml` (`lan_subnet`) | `192.168.1.0/24` | |
| Samba share and mount | `ansible/group_vars/all.yml` | share `data`, mount `/data` | UID/GID 1000 must match the owner of the share. |
| Samba password | `ansible/secrets/smb.env.sops` | sops | |
| Gitea domain and no-reply address | `ansible/group_vars/all.yml` | `gitea.emrecanaltinsoy.com` | |
| Proxmox node, bridge, storages, data pool | `infra/variables.tf` | node `pve`, bridge `vmbr0`, `local-lvm`, pool `vault`, `vault-backups` | Defaults match the live host. `fresh_host` and `data_pool` cover a new host. |
| VM and container IDs, sizes | `infra/variables.tf` | servarr 104, media 100, network 101, gitea 103, homepage 107, homeassistant 105; sizes in `lxc_sizes` and `vm_sizes` | Defaults match the live host. |
| Fresh host | `infra/envs/<node>.tfvars` or `-var fresh_host=true` | `false` | Set `true` on a new node. Skips live-only imports and creates new data volumes on `data_pool`. See [Proxmox](infra.md#fresh-host). |
| Backup target and job | `infra/envs/<node>.tfvars` (`backup_path`, `backup_job_id`), `infra/variables.tf` (guests, schedule) | `/vault/backups`, guests 100, 101, 103, 104, 105, nightly at 03:00 | Generate a new `backup_job_id` with `uuidgen` on a new node. Step 1 creates the ZFS dataset from `backup_path`. |
| Proxmox API endpoint and token | `infra/.env.sops` | sops | Create the token on the new node with the `TofuHomelab` role (see [Proxmox](infra.md#the-api-token)). |
| Homepage Proxmox token | `ansible/secrets/apps.env.sops` (`HOMEPAGE_PVE_TOKEN_ID`, `HOMEPAGE_PVE_TOKEN_SECRET`) | read-only `homepage@pve!dashboard` | Created by hand on the node (`PVEAuditor` on `/`). See [Homepage](apps.md#homepage-lxc-107). |
| Ubuntu cloud image | `infra/variables.tf` (`ubuntu_image_url`) | Ubuntu 24.04 cloud image URL | Used to build servarr. |
| Media LXC template | `infra/variables.tf` (`debian_template_url`, `debian_template_file`) | Debian 12 template, `debian-12-standard_12.12-1` | Used to build the containers. Check the version on `download.proxmox.com` before changing it. |
| Backup pull script | `scripts/pull-backups.sh` | `pve_address` from the node's tfvars; `REMOTE_DIR` from the Tofu output `backup_path` | Override with `PVE_HOST`, `REMOTE_DIR`, `DEST`. |
| Tofu state backup | `scripts/backup-tofu-state.sh` | `~/Backups/homelab-tofu` | Override with `DEST`. Run after every apply. |
| Password script | `scripts/set-qbittorrent-password.py` | TrueNAS address from `ansible/inventory/truenas.yml` | Override with `TRUENAS=user@address`. |
| iGPU | VM 104 (manual) | `0000:00:02` | Add as `root@pam`; the API token can't set it. |
| Jellyfin public URL | `media/jellyfin/.env` | blank by default; the live `.env` has its address | Set it to the address clients use. Leave it blank on a new node if you don't need it. |
| Docker network | `ARR_SUBNET_PREFIX` in `media/arr/.env.sops` | default `172.69.0` (`172.69.0.0/24`) | Only change if it clashes with your network. The first three octets are the prefix; the container IPs keep their last octet. |
| VPN | `media/arr/.env.sops` | empty (VPN off) | Fill in WireGuard values and set `-e vpn_enabled=true`. |
| App data paths | `ansible/roles/*/vars/main.yml` | TrueNAS: `/mnt/apps/homelab/...`, media at `/mnt/media/data` (`ansible/roles/truenas_stacks/vars/main.yml`) | Only change if the data lives elsewhere. |

After changing values, check with `ansible-playbook ... --check --diff -K` and `tofu -chdir=infra plan -var-file=envs/<node>.tfvars`.

## Order for a new host

The steps are scripts in `scripts/fresh-host/`, numbered in the order to run, starting with step 0. Each script does one step and is safe to re-run. Run them from the repo root. First create the node's values file, then set the variables:

```bash
cp infra/envs/example.tfvars infra/envs/<node-name>.tfvars   # fill in the addresses and a new backup_job_id
export NODE=<node-name> WORKSPACE=<node-name> FRESH_HOST=true
```

`PVE_HOST` comes from `pve_address` in that file. Set `PVE_HOST` only to override it.

| Step | Script | Where | What it does |
|------|--------|-------|--------------|
| 0 | `00_check_prerequisites.sh` | Workstation | Check the tools (tofu, ansible, sops, ssh, curl, openssl), the SSH and age keys, and the repo secret files. Installs nothing |
| 1 | `01_pve_backup_dataset.sh` | PVE host | Create the ZFS dataset for the backup storage (`backup_path` from the tfvars without the leading `/`; `BACKUP_DATASET` overrides) |
| 2 | `02_pve_tofu_token.sh` | PVE host | Create the Tofu user, role and API token. Put the printed token in `infra/.env.sops` |
| 3 | `03_check_workstation.sh` | Workstation | Check the age key, SSH to the node, and the secret names |
| 4 | `04_pve_haos_image.sh` | PVE host (Ansible) | Download and check the Home Assistant OS image |
| 5 | `05_tofu_init.sh` | Workstation | `tofu init` |
| 6 | `06_tofu_workspace.sh` | Workstation | Select or create the node's Tofu workspace |
| 7 | `07_tofu_plan.sh` | Workstation | Show the plan. Check it before the next step |
| 8 | `08_tofu_apply.sh` | Workstation | Create containers, servarr, Home Assistant, storages, backup job. Downloads the cloud image and template |
| 9 | `09_backup_tofu_state.sh` | Workstation | Copy the Tofu state outside the repo |
| 10 | `10_manual_proxmox_ui.sh` | Proxmox UI | Pause for the manual steps: iGPU and USB passthrough, and any restore from backup |
| 11 | `11_homeassistant_onboard.sh` | Workstation (Ansible) | Home Assistant onboarding on the new VM |
| 12 | `12_bootstrap_media.sh` | Workstation (Ansible) | Bootstrap the media container (admin user) |
| 13 | `13_bootstrap_network.sh` | Workstation (Ansible) | Bootstrap the network container |
| 14 | `14_bootstrap_gitea.sh` | Workstation (Ansible) | Bootstrap the gitea container |
| 15 | `15_deploy_site.sh` | Workstation (Ansible) | Deploy Pulse on servarr and Samba on media (`site.yml`, asks for sudo) |
| 16 | `16_set_qbittorrent_password.sh` | Workstation | Set the qBittorrent password on TrueNAS (uses `ansible/inventory/truenas.yml`) |
| 17 | `17_wire_arr_apps.sh` | Workstation (Ansible) | Wire the arr apps through their APIs on TrueNAS |
| 18 | `18_bootstrap_homepage.sh` | Workstation (Ansible) | Bootstrap the homepage container (admin user) |
| 19 | `19_deploy_homepage.sh` | Workstation (Ansible) | Install Homepage and its config. Run last, after the services. Needs both inventories |
| 20 | `20_truenas_stacks.sh` | Workstation (Ansible) | The TrueNAS stacks (arr, Plex, Jellyfin, Seerr, Maintainerr) and the wiring, one stack per step with a pause to check each. Needs `ansible/inventory/truenas.yml`. See [TrueNAS](truenas.md#fresh-install) |

Steps 4, 11, 12 to 14 need the generated inventory, `ansible/inventory/<node>.yml`. Create it with `python3 scripts/gen-inventory.py <node>` after step 8 (the first `tofu apply`). The addresses come from `infra/envs/<node>.tfvars`, and they must match the router reservations for the MACs in the `guests` output. The new guests must be running for steps 11 to 14.

After step 17, the SSH add-on for Home Assistant is still manual (see [Home Assistant from scratch](infra.md#home-assistant-from-scratch)).

**Caveats**
- The fresh-host path hasn't run end to end on a new node. Expect at least one fix on the first run.
- The live node's addresses are in `infra/envs/pve.tfvars` and `ansible/inventory/pve.yml` (both gitignored). A new node on the same network needs different addresses, or the live hosts must be off.

## Rebuild test

Run on the test VM (`servarr-rebuild`, VM 204) with the same spec and MAC as servarr. Result of the first run:

- [x] Create the VM from the cloud image (`tofu apply` in a scratch state, VM 204)
- [x] Bootstrap: packages, Docker, `/docker`, `/data` mount point, `/data` automount, the CIFS mount
- [x] Stacks start: pulse, arr, plex, jellyfin, samba is on the media LXC (unchanged)
- [x] Arr `config.xml` seeded: Sonarr, Radarr, Lidarr, and Prowlarr return 200 with the seeded keys
- [x] Bazarr `config.yaml` seeded: the seeded key returns 200, and no key returns 401
- [x] qBittorrent password set with `scripts/set-qbittorrent-password.py` (temporary password path)
- [x] Wiring: root folders, qBittorrent clients, Prowlarr links (`-e wire_apps=true`)
- [ ] Maintainerr wiring (`-e wire_apps=true`): Plex, Sonarr, Radarr, Seerr, and qBittorrent. Needs Plex claimed and Seerr set up first. Not yet tested on a rebuild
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
