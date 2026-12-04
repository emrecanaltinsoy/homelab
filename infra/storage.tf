# Backup storage on the vault ZFS pool (dataset vault/backups, created on the host).
resource "proxmox_storage_directory" "vault_backups" {
  id      = "vault-backups"
  path    = "/vault/backups"
  content = ["backup"]
  shared  = false
}

# Local directory storage. Adding "import" lets it hold cloud images for VM creation
# (test-vm.tf). Existing content types are unchanged.
resource "proxmox_storage_directory" "local" {
  id      = "local"
  path    = "/var/lib/vz"
  content = ["iso", "vztmpl", "backup", "import"]
  shared  = false
}
