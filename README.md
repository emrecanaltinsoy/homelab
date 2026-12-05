# Homelab

Docker stacks for the homelab, deployed with Ansible. Secrets are encrypted with sops and age. Proxmox guests will be managed with OpenTofu (not yet implemented).

## Layout

Stacks on the `servarr` VM (VM 104, `192.168.1.130`):

```bash
/docker/homelab            # compose + .env per stack, written by Ansible
├── hermes                 # compose.yml, .env (data: ~/.hermes)
├── media
│   └── arr                # compose.yml, .env, compose.gluetun.yml; app configs
└── pulse                  # compose.yml (data: pulse-data/)

/docker/plex               # compose.yml, .env (data: plex/, tautulli/, overseer/)
/docker/jellyfin           # compose.yml, .env (data: config/)

/data                      # CIFS share from the media LXC (192.168.1.129)
├── downloads
├── movies
├── music
└── shows
```

Stacks keep their existing data directories. Ansible only writes `compose.yml` and `.env` in each stack directory.

## Requirements

On the control machine:

- `ansible`
- `sops` and `age`
- The `community.docker` collection: `ansible-galaxy collection install community.docker`
- Your age private key at `~/.config/sops/age/keys.txt`. Keep a backup in a password manager.

On `servarr`:

- SSH key login for the Ansible user (`emrecan`)
- Docker and Docker Compose
- `/data` set up as an automounted CIFS share in `/etc/fstab`. Playbooks fail if it isn't CIFS.

## Secrets

Each stack with secrets has an encrypted `.env.sops` file in the repo. Plaintext `.env` files are gitignored and never committed. `.sops.yaml` holds the public key.

Edit a stack's env:

```bash
export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
sops --decrypt --input-type dotenv --output-type dotenv media/arr/.env.sops > media/arr/.env
# edit media/arr/.env
sops --encrypt --filename-override media/arr/.env.sops --input-type dotenv --output-type dotenv media/arr/.env > media/arr/.env.sops
rm media/arr/.env
```

## Deploy

Inventory is in `ansible/inventory.yml`: `servarr` (VM 104) and `media` (LXC 100, runs Samba). Roles that need sudo (`bootstrap`, `samba`) must be run with `-K`. To run one host only, use `--limit media`:

```bash
ansible-playbook -i ansible/inventory.yml ansible/site.yml --check --diff   # preview
ansible-playbook -i ansible/inventory.yml ansible/site.yml                  # apply
```

Roles in `ansible/roles/`:

| Role | Stack | Notes |
|------|-------|-------|
| `pulse` | `pulse/compose.yml` | Data kept in `/docker/homelab/pulse/pulse-data` |
| `hermes` | `hermes/compose.yml` | Env from `hermes/.env.sops`. No Docker socket mounted |
| `arr` | `media/arr/` | Checks `/data` is CIFS before starting |
| `plex` | `media/plex/compose.yml` | Tautulli stays off (see below) |
| `jellyfin` | `media/jellyfin/compose.yml` | |
| `samba` | media LXC (100), not a compose stack | Serves `/data` only. Password from `ansible/secrets/smb.env.sops` |
| `bootstrap` | servarr | User, SSH key, Docker (if missing), CIFS mount. Needs `-K` |

Before writing files, each role backs up the existing `compose.yml` and `.env` on the host as `*~` files.

### Arr stack and VPN

The arr stack runs without Gluetun by default. To use the VPN, set `vpn_enabled: true` in `ansible/roles/arr/vars/main.yml` (or pass `-e vpn_enabled=true`). That adds `compose.gluetun.yml`. The VPN values in `media/arr/.env` (WireGuard keys, `VPN_SERVICE_PROVIDER`, `FIREWALL_VPN_INPUT_PORTS`) must be filled in first.

### Tautulli

Tautulli is defined in `media/plex/compose.yml` behind the `tautulli` profile, so it doesn't start with the playbook. Start it on the server with:

```bash
cd /docker/plex && docker compose --profile tautulli up -d
```

### Hermes auth

The Hermes dashboard runs from the playbook, but the API (port 8642) and Telegram bot need Copilot auth. `OPENAI_API_KEY` is empty in `hermes/.env` on purpose. Hermes rejects classic and fine-grained personal access tokens for Copilot, so use its OAuth login on the server:

```bash
docker exec -it hermes hermes model
```

Pick the Copilot provider and follow the device-code prompt.

## Proxmox (OpenTofu)

`infra/` manages Proxmox guests with OpenTofu and the `bpg/proxmox` provider. It currently manages `servarr` (VM 104) and `media` (LXC 100), both imported with `imports.tf`.

The API token is in `infra/.env.sops`. Load it into the shell, then run the usual commands:

```bash
export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
set -a; source <(sops --decrypt --input-type dotenv --output-type dotenv infra/.env.sops); set +a
tofu -chdir=infra plan
```

`sops exec-env` doesn't work with `.env.sops` files, because it parses the file as JSON, so use the `source` form above.

State is local in `infra/terraform.tfstate` and is gitignored. Back it up, because it's the only record of what's managed.

Fields the API token can't manage (for example `hostpci`, which needs `root@pam`) are listed under `lifecycle.ignore_changes`.

## Backup and recovery

The VM disk holds everything that isn't in git: app databases, logs, Pulse's encryption key, Hermes sessions, and the arr and media-server configs. Git holds only compose files, env files (encrypted), Ansible, and Tofu.

### What to back up

| What | Where it lives | How |
|------|----------------|-----|
| servarr VM (104) and other guests | `vault-backups` (nightly) | `vzdump` (full image, includes all data) |
| Pulse data | `/docker/homelab/pulse/pulse-data` | included in the VM backup; also archive it |
| Hermes data | `~/.hermes` (uid 10000) | included in the VM backup; also archive with sudo |
| Arr, Plex, Jellyfin configs | `/docker/homelab/media/arr`, `/docker/plex`, `/docker/jellyfin` | included in the VM backup |
| Tofu state | `infra/terraform.tfstate` (local, gitignored) | copy outside the repo after every apply |
| age private key | `~/.config/sops/age/keys.txt` | password manager (never in git) |

The nightly backup is managed by OpenTofu (`infra/backups.tf`): daily at 03:00 for guests 100 (media), 101 (network), 103 (gitea), 104 (servarr), and 105 (homeassistant). It writes snapshot-mode archives to the `vault-backups` storage (directory `/vault/backups` on the vault ZFS pool, defined in `infra/storage.tf`) and keeps the last 3 per guest. Archives are zstd-compressed (the provider doesn't expose compression, so it was set through the Proxmox API; check it after applies). Uncompressed, one night is about 76 GB, which doesn't fit three nights in the 255 GB free. The `/data` mount of LXC 100 (700 GB) is excluded with `backup = false` in `infra/media.tf`.

The vault pool is on the same Proxmox host, so backups still don't protect against losing the host. Copy archives off the host by running this from your machine (needs SSH key access to `root@192.168.1.114`, set up once with `ssh-copy-id`):

```bash
scripts/pull-backups.sh   # copies to ~/homelab-backups/vzdump, skips files already there
```

Manual VM backup:

```bash
# on the PVE shell
vzdump 104 --mode snapshot --storage <storage> --compress zstd
```

### Restore the VM from backup

The fastest recovery is restoring the full image. On the PVE shell:

```bash
qmrestore /var/lib/vz/dump/vzdump-qemu-104-<timestamp>.vma.zst 104 --storage local-lvm --force
```

Then start VM 104 and check the stacks. Ansible is safe to re-run afterwards, because each role backs up the files it replaces.

### Rebuild from scratch (no backup)

This recreates the VM shell and the stacks, but not the data. Tofu can't create a new VM yet: `servarr.tf` only imports the existing one. Creating it needs a disk source (cloud image or template), which is still to be added.

1. Remove `prevent_destroy` from `infra/servarr.tf` on purpose, then `tofu apply`.
2. Bootstrap the OS: `emrecan` user and SSH key, Docker, and the CIFS mount in `/etc/fstab` with `/home/emrecan/.smbcredentials`. A bootstrap role for this is still to be written.
3. Restore the data archives into the paths in the table above.
4. Run `ansible-playbook -i ansible/inventory.yml ansible/site.yml`.
5. Manual steps that can't be automated:
   - Hardware transcoding: add the iGPU to VM 104 (`hostpci0`, `0000:00:02`) as `root@pam`. The API token can't do this.
   - Hermes: Copilot auth (`docker exec -it hermes hermes model`).
   - Plex: sign in and claim the server if the data wasn't restored.
   - Arr apps: re-link indexers and download clients if the configs weren't restored.

## App logins and wiring

Apps that have their own login get their values from `ansible/secrets/apps.env.sops`. These are used for the first setup. You can change them later.

| Variables | App | Used by |
|-----------|-----|---------|
| `QBITTORRENT_USERNAME`, `QBITTORRENT_PASSWORD` | qBittorrent | arr download clients, wiring |
| `NZBGET_USERNAME`, `NZBGET_PASSWORD` | NZBGet | Prowlarr download client |
| `JELLYFIN_ADMIN_USERNAME`, `JELLYFIN_ADMIN_PASSWORD` | Jellyfin | first admin (planned) |
| `SEERR_ADMIN_EMAIL`, `SEERR_ADMIN_PASSWORD` | Seerr | first admin (planned) |

The arr API keys (`SONARR_API_KEY` and so on) are written into each app's config on a fresh install. Existing apps keep theirs.

### Changing the qBittorrent password

```bash
scripts/set-qbittorrent-password.py
```

The script asks for the new password twice. It logs in with the current password (or the temporary one from qBittorrent's logs on a fresh install), sets the new password, updates the qBittorrent client in Sonarr, Radarr, Lidarr, and Prowlarr, and re-encrypts the value into `apps.env.sops`. It stops before changing anything if the login fails.

### Rebuild order

1. Bootstrap and deploy the stacks: `ansible-playbook -i ansible/inventory.yml ansible/site.yml -K`.
2. Set the qBittorrent password with `scripts/set-qbittorrent-password.py`. This is needed before the wiring, because Sonarr and Radarr test the client when it's added.
3. Wire the apps through their APIs: `ansible-playbook -i ansible/inventory.yml ansible/site.yml -e wire_apps=true`. This adds the root folders (`/data/shows`, `/data/movies`, `/data/music`), the qBittorrent and NZBGet clients, and the Prowlarr links to Sonarr, Radarr, and Lidarr. Each step is skipped if it already exists.
4. Add `-e vpn_enabled=true` to steps 1 and 3 if the stack runs with Gluetun. The clients then point at `gluetun` instead of the container names.

The wiring is off by default, so the live servarr isn't changed. Its apps have their own logins and keys.

### Manual steps (not automated yet)

- **iGPU passthrough** for Plex and Jellyfin: add `hostpci0 = 0000:00:02` to VM 104 as `root@pam` in the Proxmox UI. The API token can't set it.
- **Plex:** sign in and claim the server through plex.tv.
- **Hermes:** Copilot login with `docker exec -it hermes hermes model`.
- **Jellyfin:** the admin account and libraries (`/data/movies`, `/data/shows`, `/data/music`) through the startup wizard, until its API setup is written.
- **Seerr:** the setup wizard, until its API setup is written.
- **NZBGet:** the login comes from sops, but the password change script doesn't cover it yet.
- **Backups:** copy the archives off the host with `scripts/pull-backups.sh`.

## New host checklist

Use this when moving to a new network, a new Proxmox node, or a new machine. Each value is set in one place; the table says where.

| What | Where | Current value | Notes |
|------|-------|---------------|-------|
| Host IPs | `ansible/inventory.yml` | servarr `192.168.1.130`, media `192.168.1.129` | The router reserves these for the MACs below. |
| Ansible/SSH user and key | `ansible/inventory.yml`, `ansible/group_vars/all.yml` | `emrecan`, `~/.ssh/id_ed25519.pub` | Run `ssh-copy-id` for each host first. |
| LAN allowed to use Samba | `ansible/group_vars/all.yml` | `192.168.1.0/24` | |
| Samba share and mount | `ansible/group_vars/all.yml` | share `data`, mount `/data` | UID/GID 1000 must match the owner of the share. |
| Samba password | `ansible/secrets/smb.env.sops` | sops | |
| Proxmox node, bridge, storages | `infra/variables.tf` | node `pve`, bridge `vmbr0`, `local-lvm`, `vault`, `vault-backups` | Defaults match this host. |
| VM and container IDs, MACs | `infra/variables.tf` | servarr 104 (`BC:24:11:83:2B:A4`), media 100 (`BC:24:11:33:9C:59`) | A new MAC means a new DHCP reservation. |
| Backup target | `infra/variables.tf`, `infra/backups.tf` | `/vault/backups`, guests 100, 101, 103, 104, 105 | Guest IDs are in `backups.tf`. |
| Proxmox API endpoint and token | `infra/.env.sops` | sops | Create the token on the new node (see the OpenTofu section). |
| Ubuntu cloud image | `infra/test-vm.tf` | Ubuntu 24.04 cloud image URL | Used to build new VMs. |
| Backup pull script | `scripts/pull-backups.sh` | `root@192.168.1.114`, `/vault/backups/dump/` | Override with `PVE_HOST`, `REMOTE_DIR`, `DEST`. |
| Password script | `scripts/set-qbittorrent-password.py` | `emrecan@192.168.1.130` | Override with `SERVARR`. |
| iGPU | VM 104 (manual) | `0000:00:02` | Add as `root@pam`; the API token can't set it. |
| Jellyfin public URL | `media/jellyfin/.env.sops` | `http://10.0.0.121` | Set to the address clients use. |
| Time zone, UID/GID | `.env.sops` files | `Europe/Madrid`, 1000 | Set `TZ`, `PUID`, `PGID` in each `.env`. |
| Docker network | `media/arr/compose.yml` | `172.69.0.0/24` | Only change if it clashes with your network. |
| VPN | `media/arr/.env.sops` | empty (VPN off) | Fill in WireGuard values and set `-e vpn_enabled=true`. |
| App data paths | `ansible/roles/*/vars/main.yml` | `/docker/homelab/...`, `/docker/plex`, `/docker/jellyfin` | Only change if the data lives elsewhere. |

After changing values, check with `ansible-playbook ... --check --diff -K` and `tofu -chdir=infra plan`.

## Adding a new stack

1. Add `<name>/compose.yml` (and `.env.sops` if it needs secrets).
2. Add a role in `ansible/roles/<name>/` that copies the compose file and writes the decrypted env to the host.
3. Add the role to `ansible/site.yml`.
