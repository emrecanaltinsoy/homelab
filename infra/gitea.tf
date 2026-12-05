# Gitea (LXC 103): unprivileged Docker-capable container with a 50G data volume.
# Created from the template if missing, skipped if it exists (Tofu only creates what isn't
# in state). A fresh host passes gitea_data_volume = "vault" to allocate a new volume.
module "gitea" {
  source = "./modules/lxc"

  node_name     = var.pve_node
  vm_id         = 103
  hostname      = "gitea"
  unprivileged  = true
  cores         = 1
  memory        = 1024
  swap          = 512
  startup_order = 5
  nesting       = true
  keyctl        = true

  disk_datastore = var.container_storage
  disk_size      = 8

  mount_points = [
    {
      volume = var.fresh_host ? "vault" : var.gitea_data_volume
      path   = "/gitea"
      size   = "50G"
      backup = true
    },
  ]

  bridge      = var.bridge
  mac_address = "BC:24:11:E9:BD:42"
  firewall    = false

  root_password = var.admin_password
  root_ssh_keys = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
}

# The container was already in state under its old address.
moved {
  from = proxmox_virtual_environment_container.gitea
  to   = module.gitea.proxmox_virtual_environment_container.this
}
