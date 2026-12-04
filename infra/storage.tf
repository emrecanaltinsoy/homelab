# Backup storage on the vault ZFS pool (dataset vault/backups, created on the host).
resource "proxmox_storage_directory" "vault_backups" {
  id      = "vault-backups"
  path    = "/vault/backups"
  content = ["backup"]
  shared  = false
}
