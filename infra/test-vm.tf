# Ubuntu 24.04 cloud image, cached on `local` for creating VMs from scratch (see
# the create test in the README). The test VM itself was destroyed after the test.

resource "proxmox_virtual_environment_download_file" "noble_cloud_image" {
  node_name    = var.pve_node
  datastore_id = "local"
  content_type = "import"
  file_name    = "noble-server-cloudimg-amd64.qcow2"
  url          = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"

  # Wait until `local` accepts the import content type.
  depends_on = [proxmox_storage_directory.local]

  lifecycle {
    # Imported from the existing file, which has no URL in state. Changing the URL
    # here must not re-download the image.
    ignore_changes = [url]
  }
}
