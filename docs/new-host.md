# New host

Back to [README](../README.md). Previous: [Apps](apps.md).

Use this when moving to a new network, a new Proxmox node, or a new machine. Each value is set in one place, and the table says where.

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
| Proxmox API endpoint and token | `infra/.env.sops` | sops | Create the token on the new node (see [Proxmox](infra.md#the-api-token)). |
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

## Order for a new host

1. Set the Proxmox node values and create the API token ([Proxmox](infra.md)).
2. Create or import the VMs and containers with `tofu apply`.
3. Set the host IPs and the MAC reservations on the router.
4. `ssh-copy-id` to each host.
5. Bootstrap and deploy, then the qBittorrent password and the wiring ([Apps](apps.md#rebuild-order)).
6. Restore data from a backup if you have one ([Backup and recovery](backup-recovery.md#restore-the-vm-from-backup)).
7. Do the manual steps ([Apps](apps.md#manual-steps)).

## Rebuild test

Before trusting the from-scratch path, run it once on a test machine, and record the result here:

- [ ] Create the VM from the cloud image (`tofu apply`, the create path)
- [ ] Bootstrap (`bootstrap` role) completes and the CIFS mount works
- [ ] Stacks start (`pulse`, `hermes`, `arr`, `plex`, `jellyfin`)
- [ ] Arr `config.xml` and Bazarr `config.yaml` are seeded, and the apps start with those keys (the minimal-file behavior is still unverified)
- [ ] qBittorrent password is set, and `scripts/set-qbittorrent-password.py` works
- [ ] Wiring adds the root folders, clients, and Prowlarr links (`-e wire_apps=true`)
- [ ] Manual steps done
