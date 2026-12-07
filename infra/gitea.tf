# Gitea (LXC 103): unprivileged Docker-capable container with a data volume.
# Created from the template if missing, skipped if it exists (Tofu only creates what isn't
# in state). A fresh host (fresh_host = true) creates a new volume on data_pool.
module "gitea" {
  source = "./modules/lxc"

  node_name        = var.pve_node
  vm_id            = var.gitea_ct_id
  hostname         = "gitea"
  unprivileged     = true
  cores            = var.lxc_sizes.gitea.cores
  memory           = var.lxc_sizes.gitea.memory
  swap             = var.lxc_sizes.gitea.swap
  startup_order    = 5
  nesting          = true
  keyctl           = true
  template_file_id = "local:vztmpl/${var.debian_template_file}"

  disk_datastore = var.container_storage
  disk_size      = var.lxc_sizes.gitea.disk_size

  mount_points = [
    {
      volume = var.fresh_host ? var.data_pool : var.gitea_data_volume
      path   = "/gitea"
      size   = var.gitea_data_size
      backup = true
    },
  ]

  bridge   = var.bridge
  firewall = false

  root_password = var.admin_password
  root_ssh_keys = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
}

# The container was already in state under its old address.
moved {
  from = proxmox_virtual_environment_container.gitea
  to   = module.gitea.proxmox_virtual_environment_container.this
}
