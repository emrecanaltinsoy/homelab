# Media LXC (100): Samba server for /data. Same module as the other containers.
# Created from the template if missing, skipped if it exists (Tofu only creates what isn't
# in state). A fresh host passes media_volume = "vault" to allocate a new 700G /data volume.
module "media" {
  source = "./modules/lxc"

  node_name     = var.pve_node
  vm_id         = var.media_ct_id
  hostname      = "media"
  unprivileged  = true
  cores         = 1
  memory        = 2048
  swap          = 1024
  startup_order = 1
  # Media is the first container up. Give the mounts time to settle before the others start.
  startup_up_delay = 120

  disk_datastore = var.container_storage
  disk_size      = 32

  mount_points = [
    {
      volume = var.fresh_host ? "vault" : var.media_volume
      path   = "/data"
      size   = "700G"
      backup = false # 700G media share; not part of the VM/LXC backup
    },
    {
      volume = var.docker_volume
      path   = "/docker"
      size   = "40G"
      backup = true
    },
  ]

  bridge      = var.bridge
  mac_address = var.media_mac
  firewall    = true

  root_password = var.admin_password
  root_ssh_keys = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
}

# The container was already in state under its old address.
moved {
  from = proxmox_virtual_environment_container.media
  to   = module.media.proxmox_virtual_environment_container.this
}
