# Debian 12 LXC template, used by the network, gitea, pulse and homarr containers when they are
# created from scratch. Only downloaded when it's missing.

resource "proxmox_download_file" "debian_lxc_template" {
  node_name           = var.pve_node
  datastore_id        = "local"
  content_type        = "vztmpl"
  file_name           = var.debian_template_file
  url                 = var.debian_template_url
  overwrite_unmanaged = true

  depends_on = [proxmox_storage_directory.local]

  lifecycle {
    # Imported from the existing file, which has no URL in state. Changing the URL
    # here must not re-download the template.
    ignore_changes = [url]
  }
}
