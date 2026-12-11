# Backup and recovery

Back to [README](../README.md). Previous: [Proxmox (OpenTofu)](infra.md). Next: [Apps](apps.md).

The VM disk holds everything that isn't in git: app databases, logs, Pulse's encryption key, and the arr and media-server configs. Git holds only compose files, env files (encrypted), Ansible, and Tofu.

## What to back up

| What | Where it lives | How |
|------|----------------|-----|
| servarr VM (104) and other guests | `vault-backups` (nightly) | `vzdump` (full image, includes all data) |
| Pulse data | `/docker/homelab/pulse/pulse-data` | included in the VM backup; also archive it |
| Arr, Plex, Jellyfin, Seerr, Maintainerr configs | TrueNAS `/mnt/apps/homelab` (apps dataset) | not in the Proxmox backups. Use TrueNAS snapshots and replication, see [TrueNAS](truenas.md#after-cutover) |
| Media | TrueNAS `/mnt/media/data` (media dataset) | not backed up yet. Set up TrueNAS snapshots and replication |
| Tofu state | `infra/terraform.tfstate` (local, gitignored) | back up after every apply with `scripts/backup-tofu-state.sh` (copies to `~/Backups/homelab-tofu`) |
| age private key | `~/.config/sops/age/keys.txt` | password manager (never in git) |

## Nightly backup

The nightly backup is managed by OpenTofu (`infra/backups.tf`): daily at 03:00 for guests 100 (media), 101 (network), 103 (gitea), 104 (servarr), and 105 (homeassistant). It writes snapshot-mode archives to the `vault-backups` storage (directory `/vault/backups` on the vault ZFS pool, defined in `infra/storage.tf`) and keeps the last 3 per guest.

- **Compression:** zstd. The provider doesn't expose it, so it was set through the Proxmox API (`PUT /cluster/backup/<id>`). Check it after applies.
- **Size:** zstd archives from the Dec 6 to Dec 8 runs: LXC 100 about 296 MB (`/data` excluded), LXC 101 about 885 MB, LXC 103 about 833 MB, VM 104 about 20 GB, VM 105 about 9 to 12 GB. Three nights per guest fit in the `vault-backups` storage.
- **`/data` excluded:** the 700 GB media share on LXC 100 has `backup = false` in `infra/media.tf`.

The vault pool is on the same Proxmox host, so backups still don't protect against losing the host. Copy archives off the host (see below).

## Copy archives off the host

Run this from your machine. It needs SSH key access to `root@<pve-ip>`, set up once with `ssh-copy-id root@<pve-ip>`:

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

**Restore to a new ID (test):** this checks a backup without touching the live guest. Use an ID that's free, and `--unique` so the copy gets its own MAC and SMBIOS UUID. Put it on `vault`, not `local-lvm`, because the live VMs run from the thin pool and a full pool would stop them:

```bash
qmrestore /vault/backups/dump/vzdump-qemu-104-<timestamp>.vma.zst 204 --storage vault --unique 1
```

Then fix the config before anything else. The copy must not use the live guest's disks or devices:

- `qm set 204 --delete efidisk0`: the archive's EFI disk points at the live VM's volume (`local-lvm:vm-104-disk-0`). `--delete` only removes the reference. Afterwards, check that the source volume still exists.
- `qm set 204 --delete hostpci0`: the iGPU belongs to the live VM.
- `qm set 204 --onboot 0 --delete startup`: so the copy doesn't start on a host reboot.

To check the disk without booting it, map it, mount the ext4 partition read-only, and unmap it:

```bash
kpartx -arv /dev/zvol/vault/vm-204-disk-0
mount -o ro,noload /dev/mapper/vm-204-disk-0p2 /mnt/204   # noload skips the journal replay
# ... check /mnt/204/docker ...
umount /mnt/204 && kpartx -dv /dev/zvol/vault/vm-204-disk-0
```

Result on Dec 8: VM 204 (from the Dec 8 backup) had its app data in place: Pulse, the arr configs, `/docker/plex`, and `/docker/jellyfin`. Booting it needs a link-down NIC and less memory, or the live `/data` share gets written to. The iGPU test needs the live VM stopped.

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

**Restore to a new ID (test):** `pct restore <new-id> <archive> --storage vault --unique 1`, then `pct set <new-id> --onboot 0`. The copy keeps the archived root size. The Dec 8 archive of CT 101 has 4 GB, from before its resize to 8 GB, and the resize only reaches the backups on the next nightly run. Check the data with `pct mount <new-id>` and unmount it with `pct unmount <new-id>` when done. Result on Dec 8: CT 101's NPM database passes `PRAGMA integrity_check`, and CT 103's restored copy has all 19 repos, the same as the live one.

A copy that runs on another IP needs the gitea settings changed, or login redirects to the live domain and fails. In `[server]` in `/etc/gitea/app.ini`, set `ROOT_URL`, `DOMAIN` and `SSH_DOMAIN` to the copy's address, then restart gitea. The role writes `app.ini` only on a fresh install, so Ansible doesn't undo this. Before a copy is used, check that the mailer is off (`[mailer] ENABLED`) and that no webhooks are set (`select count(*) from webhook;` in `/var/lib/gitea/data/gitea.db`), so it can't send mail or fire hooks at live services.

## Rebuild from scratch (no backup)

This recreates the VM and the stacks, but not the app data. In order:

1. **VM:** `tofu apply` creates VM 104 from the cloud image if it's missing (see [Proxmox (OpenTofu)](infra.md#creating-servarr-from-scratch)). If the media LXC (100) is also missing, see [Creating the media LXC](infra.md#creating-the-media-lxc-from-scratch) first.
2. **Passthrough:** add `hostpci0 = 0000:00:02` as `root@pam`.
3. **Bootstrap and deploy:** `ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml -K`. This sets up the user, Docker, the CIFS mount, and Pulse. The arr, Plex and Jellyfin stacks are on TrueNAS, see [TrueNAS](truenas.md).
4. **Wiring:** follow the rebuild order in [Apps](apps.md#rebuild-order).
5. **Manual steps:** listed in [Apps](apps.md#manual-steps).

The data isn't restored in this path. The media share (`/data`) is on the media LXC and survives. The app databases, Pulse's encryption key, and Plex and Jellyfin libraries are lost, which is why the nightly backup matters.

The from-scratch path was tested on a scratch VM. The results are in [New host](new-host.md#rebuild-test).
