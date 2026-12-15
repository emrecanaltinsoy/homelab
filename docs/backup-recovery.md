# Backup and recovery

Back to [README](../README.md). Previous: [Proxmox (OpenTofu)](infra.md). Next: [Apps](apps.md).

The guest disks hold everything that isn't in git: app databases, logs, Pulse's encryption key, and the NPM and gitea data. Git holds only compose files, env files (encrypted), Ansible, and Tofu.

## What to back up

| What | Where it lives | How |
|------|----------------|-----|
| Guests (network 101, gitea 103, homeassistant 105, pulse 106, homarr 108) | `vault-backups` (nightly) | `vzdump` (full image, includes all data) |
| Pulse data | `/docker/homelab/pulse/pulse-data` | included in the LXC 106 backup; also archive it |
| Arr, Plex, Jellyfin, Seerr, Maintainerr, Tailscale configs and state | TrueNAS `/mnt/apps/homelab` (apps dataset) | not in the Proxmox backups. Use TrueNAS snapshots and replication, see [TrueNAS](truenas.md#backups) |
| Media | TrueNAS `/mnt/media/data` (media dataset) | not backed up yet. Set up TrueNAS snapshots and replication |
| Tofu state | `infra/terraform.tfstate` (local, gitignored) | back up after every apply with `scripts/backup-tofu-state.sh` (copies to `~/Backups/homelab-tofu`) |
| age private key | `~/.config/sops/age/keys.txt` | password manager (never in git) |

## Nightly backup

The nightly backup is managed by OpenTofu (`infra/backups.tf`): daily at 03:00 for guests 101 (network), 103 (gitea), 105 (homeassistant), 106 (pulse) and 108 (homarr). It writes snapshot-mode archives to the `vault-backups` storage (directory `/vault/backups` on the vault ZFS pool, defined in `infra/storage.tf`) and keeps the last 3 per guest.

- **Compression:** zstd. The provider doesn't expose it, so it was set through the Proxmox API (`PUT /cluster/backup/<id>`). Check it after applies.

The vault pool is on the same Proxmox host, so backups still don't protect against losing the host. Copy archives off the host (see below).

## Copy archives off the host

Run this from your machine. It needs SSH key access to `root@<pve-ip>`, set up once with `ssh-copy-id root@<pve-ip>`:

```bash
scripts/pull-backups.sh   # copies to ~/homelab-backups/vzdump, skips files already there
```

## Manual backup

On the PVE shell, one guest at a time. The nightly storage is `vault-backups`:

```bash
vzdump 106 --storage vault-backups --mode snapshot --compress zstd   # Pulse LXC
```

Manual backups count toward the keep-last-3 retention of the nightly job, so they can push out an older nightly one.

## Restore a VM from backup

Only the Home Assistant VM (105) is a VM in the backup job. The fastest recovery is restoring the full image. On the PVE shell, stop the VM first, then restore:

```bash
qmrestore /vault/backups/dump/vzdump-qemu-105-<timestamp>.vma.zst 105 --storage local-lvm --force
```

Note: restoring the archive also restores its PCI passthrough line, and that needs `root@pam`. The restore must run on the PVE shell as root, not through the API. Start the VM and check Home Assistant.

**Restore to a new ID (test):** this checks a backup without touching the live guest. Use an ID that's free, and `--unique` so the copy gets its own MAC and SMBIOS UUID. Put it on `vault`, not `local-lvm`, because the live VMs run from the thin pool and a full pool would stop them:

```bash
qmrestore /vault/backups/dump/vzdump-qemu-105-<timestamp>.vma.zst <new-id> --storage vault --unique 1
```

Then fix the config before anything else. The copy must not use the live guest's disks or devices:

- `qm set <new-id> --delete efidisk0`: the archive's EFI disk points at the live VM's volume (`local-lvm:vm-105-disk-0`). `--delete` only removes the reference. Afterwards, check that the source volume still exists.
- `qm set <new-id> --delete hostpci0`: passthrough belongs to the live VM.
- `qm set <new-id> --onboot 0 --delete startup`: so the copy doesn't start on a host reboot.

## Restore an LXC from backup

Gitea's repositories are on the `/gitea` volume of LXC 103, so the container backup includes them. Containers are backed up as `.tar.zst` archives. On the PVE shell, stop the container and make sure it's gone, then restore it under the same ID:

```bash
pct stop 101                     # if it's still running
pct destroy 101 --purge          # only if you're replacing it
pct restore 101 /vault/backups/dump/vzdump-lxc-101-<timestamp>.tar.zst --storage local-lvm --force
pct start 101
```

Use `--storage vault` for a container whose data lives on the vault pool. Check the restored container, then rerun the Ansible plays. Each container's data (NPM database, gitea repos) comes back with the archive.

Tofu's state doesn't change on a restore, because the container keeps its ID and settings.

**Restore to a new ID (test):** `pct restore <new-id> <archive> --storage vault --unique 1`, then `pct set <new-id> --onboot 0`. Check the data with `pct mount <new-id>` and unmount it with `pct unmount <new-id>` when done.

A copy that runs on another IP needs the gitea settings changed, or login redirects to the live domain and fails. In `[server]` in `/etc/gitea/app.ini`, set `ROOT_URL`, `DOMAIN` and `SSH_DOMAIN` to the copy's address, then restart gitea. The role writes `app.ini` only on a fresh install, so Ansible doesn't undo this. Before a copy is used, check that the mailer is off (`[mailer] ENABLED`) and that no webhooks are set (`select count(*) from webhook;` in `/var/lib/gitea/data/gitea.db`), so it can't send mail or fire hooks at live services.

## Rebuild from scratch (no backup)

This recreates the containers and the stacks, but not the app data. In order:

1. **Container:** `tofu apply` creates LXC 106 from the template if it's missing (see [Proxmox (OpenTofu)](infra.md)).
2. **Bootstrap:** `lxc-bootstrap.yml --limit pulse` (as root, on a new container).
3. **Deploy:** `ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml -K`. This sets up Docker and Pulse. The arr, Plex and Jellyfin stacks are on TrueNAS, see [TrueNAS](truenas.md).
4. **Wiring:** follow the rebuild order in [Apps](apps.md#rebuild-order).
5. **Manual steps:** listed in [Apps](apps.md#manual-steps).

The data isn't restored in this path. The media is on TrueNAS and isn't affected by a Proxmox rebuild. Pulse's encryption key and any Pulse settings are lost, which is why the nightly backup matters.
