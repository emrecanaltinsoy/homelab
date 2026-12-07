# Debian 12 LXC template for creating the media container (LXC 100) from scratch.
# Only used when the container is missing. The live container was imported, so
# operating_system is ignored after import (see media.tf).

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
