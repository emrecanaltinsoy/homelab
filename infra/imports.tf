# One-time import of the existing servarr VM. Safe to keep; Tofu ignores it after import.
import {
  to = proxmox_virtual_environment_vm.servarr
  id = "pve/104"
}

# Media LXC (container 100).
import {
  to = proxmox_virtual_environment_container.media
  id = "pve/100"
}

# Backup storage on the vault pool.
import {
  to = proxmox_storage_directory.vault_backups
  id = "vault-backups"
}

# Local directory storage (content types extended for cloud images).
import {
  to = proxmox_storage_directory.local
  id = "local"
}
