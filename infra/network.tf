# Network LXC (101): Nginx Proxy Manager. The stack is in network/ and ansible/roles/network.
# Privileged, as on the live container (changing it would force a rebuild).
module "network" {
  source = "./modules/lxc"

  node_name        = var.pve_node
  vm_id            = var.network_ct_id
  hostname         = "network"
  unprivileged     = false
  cores            = var.lxc_sizes.network.cores
  memory           = var.lxc_sizes.network.memory
  swap             = var.lxc_sizes.network.swap
  startup_order    = 4
  template_file_id = "local:vztmpl/${var.debian_template_file}"

  disk_datastore = var.container_storage
  disk_size      = var.lxc_sizes.network.disk_size

  bridge   = var.bridge
  firewall = false

  root_password = var.admin_password
  root_ssh_keys = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
}

# The container was already in state under its old address.
moved {
  from = proxmox_virtual_environment_container.network
  to   = module.network.proxmox_virtual_environment_container.this
}
