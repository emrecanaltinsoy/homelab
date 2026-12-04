# Nightly backup of the Tofu-managed guests to the `local` storage (only storage
# with the backup content type). Snapshot mode, 3 backups kept per guest.
# The /data mount on LXC 100 is excluded (backup = false on its mount point).
resource "proxmox_backup_job" "nightly" {
  id            = "backup-51df4dcc-9a3c-4c82-8c3e-88d7e0859124"
  storage       = "local"
  schedule      = "*-*-* 03:00"
  vmid          = ["100", "104"]
  prune_backups = { "keep-last" = "3" }
  notes_template = "{{guestname}} {{vmid}} nightly"
  comment       = "Nightly backup of servarr and media LXC (managed by OpenTofu)"
}
