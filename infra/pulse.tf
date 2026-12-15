# Pulse monitoring (LXC 106): unprivileged, runs Pulse in Docker. Created from the template if missing, skipped if it
# exists. The stack and its data are set up by ansible/site.yml (roles/pulse).
module "pulse" {
  source = "./modules/lxc"

  node_name        = var.pve_node
  vm_id            = var.pulse_ct_id
  hostname         = "pulse"
  unprivileged     = true
  nesting          = true # Docker inside the container
  cores            = var.lxc_sizes.pulse.cores
  memory           = var.lxc_sizes.pulse.memory
  swap             = var.lxc_sizes.pulse.swap
  startup_order    = 3
  template_file_id = "local:vztmpl/${var.debian_template_file}"

  disk_datastore = var.container_storage
  disk_size      = var.lxc_sizes.pulse.disk_size

  bridge   = var.bridge
  firewall = false

  root_password = var.admin_password
  root_ssh_keys = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
}
