# Media LXC (100): Samba server for /data. Same module as the other containers.
# Created from the template if missing, skipped if it exists (Tofu only creates what isn't
# in state). A fresh host creates a new /data volume on data_pool (fresh_host = true).
module "media" {
  source = "./modules/lxc"

  node_name     = var.pve_node
  vm_id         = var.media_ct_id
  hostname      = "media"
  unprivileged  = true
  cores         = var.lxc_sizes.media.cores
  memory        = var.lxc_sizes.media.memory
  swap          = var.lxc_sizes.media.swap
  startup_order = 1
  # Media is the first container up. Give the mounts time to settle before the others start.
  startup_up_delay = 120
  template_file_id = "local:vztmpl/${var.debian_template_file}"

  disk_datastore = var.container_storage
  disk_size      = var.lxc_sizes.media.disk_size

  mount_points = [
    {
      volume = var.fresh_host ? var.data_pool : var.media_volume
      path   = "/data"
      size   = var.media_data_size
      backup = false # media share; not part of the VM/LXC backup
    },
    {
      volume = var.docker_volume
      path   = "/docker"
      size   = var.media_docker_size
      backup = true
    },
  ]

  bridge   = var.bridge
  firewall = true

  root_password = var.admin_password
  root_ssh_keys = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
}

# The container was already in state under its old address.
moved {
  from = proxmox_virtual_environment_container.media
  to   = module.media.proxmox_virtual_environment_container.this
}
