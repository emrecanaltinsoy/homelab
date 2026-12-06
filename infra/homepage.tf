# Homepage dashboard (LXC 107): unprivileged, runs Homepage in Docker. Created from the template
# if missing, skipped if it exists. The stack and its config are set up by ansible/homepage.yml.
module "homepage" {
  source = "./modules/lxc"

  node_name     = var.pve_node
  vm_id         = 107
  hostname      = "homepage"
  unprivileged  = true
  nesting       = true # Docker inside the container
  cores         = 2
  memory        = 2048
  swap          = 512
  startup_order = 6

  disk_datastore = var.container_storage
  disk_size      = 8

  bridge      = var.bridge
  mac_address = "BC:24:11:5A:0C:07"
  firewall    = false

  root_password = var.admin_password
  root_ssh_keys = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
}
