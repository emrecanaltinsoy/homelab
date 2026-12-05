# One-time import of the existing servarr VM. Safe to keep; Tofu ignores it after import.
import {
  to = proxmox_virtual_environment_vm.servarr
  id = "${var.pve_node}/${var.servarr_vm_id}"
}

# Media LXC (container 100).
import {
  to = proxmox_virtual_environment_container.media
  id = "${var.pve_node}/${var.media_ct_id}"
}

# Backup storage on the vault pool.
import {
  to = proxmox_storage_directory.vault_backups
  id = var.backup_storage_id
}

# Local directory storage (content types extended for cloud images).
import {
  to = proxmox_storage_directory.local
  id = "local"
}

# Nightly backup job (created by hand, then managed here).
import {
  to = proxmox_backup_job.nightly
  id = "backup-51df4dcc-9a3c-4c82-8c3e-88d7e0859124"
}

# Community-script guests (see guests.tf).
import {
  to = proxmox_virtual_environment_container.network
  id = "${var.pve_node}/101"
}

import {
  to = proxmox_virtual_environment_container.gitea
  id = "${var.pve_node}/103"
}

import {
  to = proxmox_virtual_environment_vm.homeassistant
  id = "${var.pve_node}/105"
}
