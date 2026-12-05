# Backup and recovery

Back to [README](../README.md). Previous: [Proxmox (OpenTofu)](infra.md). Next: [Apps](apps.md).

The VM disk holds everything that isn't in git: app databases, logs, Pulse's encryption key, Hermes sessions, and the arr and media-server configs. Git holds only compose files, env files (encrypted), Ansible, and Tofu.

## What to back up

| What | Where it lives | How |
|------|----------------|-----|
| servarr VM (104) and other guests | `vault-backups` (nightly) | `vzdump` (full image, includes all data) |
| Pulse data | `/docker/homelab/pulse/pulse-data` | included in the VM backup; also archive it |
| Hermes data | `~/.hermes` (uid 10000) | included in the VM backup; also archive with sudo |
| Arr, Plex, Jellyfin configs | `/docker/homelab/media/arr`, `/docker/plex`, `/docker/jellyfin` | included in the VM backup |
| Tofu state | `infra/terraform.tfstate` (local, gitignored) | back up after every apply with `scripts/backup-tofu-state.sh` (copies to `~/Backups/homelab-tofu`) |
| age private key | `~/.config/sops/age/keys.txt` | password manager (never in git) |

## Nightly backup

The nightly backup is managed by OpenTofu (`infra/backups.tf`): daily at 03:00 for guests 100 (media), 101 (network), 103 (gitea), 104 (servarr), and 105 (homeassistant). It writes snapshot-mode archives to the `vault-backups` storage (directory `/vault/backups` on the vault ZFS pool, defined in `infra/storage.tf`) and keeps the last 3 per guest.

- **Compression:** zstd. The provider doesn't expose it, so it was set through the Proxmox API (`PUT /cluster/backup/<id>`). Check it after applies.
- **Size:** uncompressed, one night is about 76 GB, which doesn't fit three nights in the 255 GB free. With zstd it should be much smaller. Check the first compressed run.
- **`/data` excluded:** the 700 GB media share on LXC 100 has `backup = false` in `infra/media.tf`.

The vault pool is on the same Proxmox host, so backups still don't protect against losing the host. Copy archives off the host (see below).

## Copy archives off the host

Run this from your machine. It needs SSH key access to `root@192.168.1.114`, set up once with `ssh-copy-id root@192.168.1.114`:

```bash
scripts/pull-backups.sh   # copies to ~/homelab-backups/vzdump, skips files already there
```

## Manual VM backup

On the PVE shell, one guest at a time. The nightly storage is `vault-backups`:

```bash
vzdump 104 --storage vault-backups --mode snapshot --compress zstd   # VM 104 (servarr)
vzdump 100 --storage vault-backups --mode snapshot --compress zstd   # LXC 100 (media); /data is excluded
```

Manual backups count toward the keep-last-3 retention of the nightly job, so they can push out an older nightly one.

## Restore the VM from backup

The fastest recovery is restoring the full image. On the PVE shell, stop the VM first, then restore:

```bash
qmrestore /vault/backups/dump/vzdump-qemu-104-<timestamp>.vma.zst 104 --storage local-lvm --force
```

Note: restoring the archive also restores its PCI passthrough line, and that needs `root@pam`. The restore must run on the PVE shell as root, not through the API. Start the VM and check the stacks. Ansible is safe to re-run afterwards, because each role backs up the files it replaces.

## Restore an LXC from backup

Gitea's repositories are on the `/gitea` volume of LXC 103, so the container backup includes them. Containers (media 100, network 101, gitea 103) are backed up as `.tar.zst` archives (the `.tar` from before Dec 6 is uncompressed). On the PVE shell, stop the container and make sure it's gone, then restore it under the same ID:

```bash
pct stop 101                     # if it's still running
pct destroy 101 --purge          # only if you're replacing it
pct restore 101 /vault/backups/dump/vzdump-lxc-101-<timestamp>.tar.zst --storage local-lvm --force
pct start 101
```

Use `--storage vault` for a container whose data lives on the vault pool. Check the restored container, then rerun the Ansible plays. Each container's data (NPM database, gitea repos, the media config) comes back with the archive. The media share on `/data` is excluded from backups, so restore it separately.

Tofu's state doesn't change on a restore, because the container keeps its ID and settings.

A test restore to a new VM ID (204) failed on the `hostpci0` line when it was run through the API. A second attempt from the shell was stopped before it finished, and VM 204 was purged. The restore test is still open.

## Rebuild from scratch (no backup)

This recreates the VM and the stacks, but not the app data. In order:

1. **VM:** `tofu apply` creates VM 104 from the cloud image if it's missing (see [Proxmox (OpenTofu)](infra.md#creating-servarr-from-scratch)). If the media LXC (100) is also missing, see [Creating the media LXC](infra.md#creating-the-media-lxc-from-scratch) first.
2. **Passthrough:** add `hostpci0 = 0000:00:02` as `root@pam`.
3. **Bootstrap and deploy:** `ansible-playbook -i ansible/inventory.yml ansible/site.yml -K`. This sets up the user, Docker, the CIFS mount, the stacks, and the arr API keys.
4. **Wiring:** follow the rebuild order in [Apps](apps.md#rebuild-order).
5. **Manual steps:** listed in [Apps](apps.md#manual-steps).

The data isn't restored in this path. The media share (`/data`) is on the media LXC and survives. The app databases, Pulse's encryption key, Hermes sessions, and Plex and Jellyfin libraries are lost, which is why the nightly backup matters.

The from-scratch path was tested on a scratch VM. The results are in [New host](new-host.md#rebuild-test).
