# Homarr dashboard test (LXC 108): unprivileged, runs Homarr in Docker. Created from the template
# if missing, skipped if it exists. The stack is set up by ansible/homarr.yml.
module "homarr" {
  source = "./modules/lxc"

  node_name        = var.pve_node
  vm_id            = var.homarr_ct_id
  hostname         = "homarr"
  unprivileged     = true
  nesting          = true # Docker inside the container
  cores            = var.lxc_sizes.homarr.cores
  memory           = var.lxc_sizes.homarr.memory
  swap             = var.lxc_sizes.homarr.swap
  startup_order    = 6
  template_file_id = "local:vztmpl/${var.debian_template_file}"

  disk_datastore = var.container_storage
  disk_size      = var.lxc_sizes.homarr.disk_size

  bridge   = var.bridge
  firewall = false

  root_password = var.admin_password
  root_ssh_keys = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
}
