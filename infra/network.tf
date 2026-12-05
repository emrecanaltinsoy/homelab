# Network LXC (101): Nginx Proxy Manager. The stack is in network/ and ansible/roles/network.
# Privileged, as on the live container (changing it would force a rebuild).
module "network" {
  source = "./modules/lxc"

  node_name     = var.pve_node
  vm_id         = 101
  hostname      = "network"
  unprivileged  = false
  cores         = 1
  memory        = 1024
  swap          = 512
  startup_order = 4

  disk_datastore = var.container_storage
  disk_size      = 4

  bridge      = var.bridge
  mac_address = "BC:24:11:75:99:D3"
  firewall    = false

  root_password = var.admin_password
  root_ssh_keys = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
}

# The container was already in state under its old address.
moved {
  from = proxmox_virtual_environment_container.network
  to   = module.network.proxmox_virtual_environment_container.this
}
