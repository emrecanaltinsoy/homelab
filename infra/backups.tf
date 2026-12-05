# Nightly backup of the data-bearing guests to the vault-backups storage (vault ZFS
# pool). Snapshot mode, 3 backups kept per guest.
# The /data mount on LXC 100 is excluded (backup = false on its mount point).
# Compression is zstd. The provider doesn't expose it, so it was set with the API
# (PUT /cluster/backup/<id> compress=zstd). Check it after any apply.
resource "proxmox_backup_job" "nightly" {
  id            = "backup-51df4dcc-9a3c-4c82-8c3e-88d7e0859124"
  storage       = proxmox_storage_directory.vault_backups.id
  schedule      = "*-*-* 03:00"
  vmid          = ["100", "101", "103", "104", "105"]
  prune_backups = { "keep-last" = "3" }
  notes_template = "{{guestname}} {{vmid}} nightly"
  comment       = "Nightly backup: servarr, media, network, gitea, homeassistant (managed by OpenTofu)"
}
