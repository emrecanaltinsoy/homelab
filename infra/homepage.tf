# Homepage dashboard (LXC 107): unprivileged, runs Homepage in Docker. Created from the template
# if missing, skipped if it exists. The stack and its config are set up by ansible/homepage.yml.
module "homepage" {
  source = "./modules/lxc"

  node_name        = var.pve_node
  vm_id            = var.homepage_ct_id
  hostname         = "homepage"
  unprivileged     = true
  nesting          = true # Docker inside the container
  cores            = var.lxc_sizes.homepage.cores
  memory           = var.lxc_sizes.homepage.memory
  swap             = var.lxc_sizes.homepage.swap
  startup_order    = 6
  template_file_id = "local:vztmpl/${var.debian_template_file}"

  disk_datastore = var.container_storage
  disk_size      = var.lxc_sizes.homepage.disk_size

  bridge   = var.bridge
  firewall = false

  root_password = var.admin_password
  root_ssh_keys = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
}
