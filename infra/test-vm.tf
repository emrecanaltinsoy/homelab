# Ubuntu 24.04 cloud image, cached on `local` for creating VMs from scratch (see
# the create test in the README). The test VM itself was destroyed after the test.

resource "proxmox_download_file" "noble_cloud_image" {
  node_name    = var.pve_node
  datastore_id = "local"
  content_type = "import"
  file_name    = var.ubuntu_image_file
  url          = var.ubuntu_image_url

  # Wait until `local` accepts the import content type.
  depends_on = [proxmox_storage_directory.local]

  lifecycle {
    # Imported from the existing file, which has no URL in state. Changing the URL
    # here must not re-download the image.
    ignore_changes = [url]
  }
}
