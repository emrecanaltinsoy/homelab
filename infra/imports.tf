# One-time import of the existing servarr VM. Safe to keep; Tofu ignores it after import.
import {
  for_each = var.fresh_host ? toset([]) : toset(["live"])
  to       = proxmox_virtual_environment_vm.servarr
  id       = "${var.pve_node}/${var.servarr_vm_id}"
}

# Backup storage on the vault pool.
import {
  for_each = var.fresh_host ? toset([]) : toset(["live"])
  to       = proxmox_storage_directory.vault_backups
  id       = var.backup_storage_id
}

# Local directory storage (content types extended for cloud images).
import {
  to = proxmox_storage_directory.local
  id = "local"
}

# Nightly backup job (created by hand, then managed here).
import {
  for_each = var.fresh_host ? toset([]) : toset(["live"])
  to       = proxmox_backup_job.nightly
  id       = "backup-51df4dcc-9a3c-4c82-8c3e-88d7e0859124"
}

# Home Assistant OS VM (live VM 105). Skipped on a fresh host, where the VM is created from
# the HAOS image instead (see homeassistant.tf).
import {
  for_each = var.fresh_host ? toset([]) : toset(["live"])
  to       = proxmox_virtual_environment_vm.homeassistant
  id       = "${var.pve_node}/${var.homeassistant_vm_id}"
}
