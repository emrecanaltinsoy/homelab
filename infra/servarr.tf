# servarr VM (VM 104). Matches the config on PVE as of the initial import.
# Fields the API token can't manage (hostpci, which needs root@pam) and
# fields Proxmox generates (uuid, vmgenid, disk ids) are ignored.
resource "proxmox_virtual_environment_vm" "servarr" {
  node_name = var.pve_node
  vm_id     = var.servarr_vm_id
  name      = "servarr"
  on_boot   = true

  started = true

  startup {
    order      = 2
    up_delay   = 60
    down_delay = null
  }

  cpu {
    cores = var.vm_sizes.servarr.cores
    type  = "x86-64-v2-AES"
  }

  memory {
    dedicated = var.vm_sizes.servarr.memory
  }

  bios = "seabios" # live VM has no bios line in qm config, so it boots with SeaBIOS

  efi_disk {
    datastore_id      = var.vm_storage
    file_format       = "raw"
    type              = "4m"
    pre_enrolled_keys = true
  }

  disk {
    datastore_id = var.vm_storage
    interface    = "scsi0"
    size         = var.vm_sizes.servarr.disk_size
    iothread     = true
    # Used only when VM 104 is created from scratch (cloud image, resized to 50G).
    import_from = proxmox_download_file.noble_cloud_image.id
  }

  scsi_hardware = "virtio-scsi-single"

  network_device {
    bridge   = var.bridge
    model    = "virtio"
    firewall = true
  }

  operating_system {
    type = "l26"
  }

  # Used only when the VM is created from scratch. The live VM was imported, so these
  # are ignored after creation.
  initialization {
    user_account {
      username = var.admin_user
      password = var.admin_password
      keys     = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
    }
    ip_config {
      ipv4 {
        address = "dhcp"
      }
    }
  }

  lifecycle {
    # Guard against accidental destroy. Remove only for a deliberate rebuild.
    prevent_destroy = true
    ignore_changes = [
      hostpci,
      tags,
      network_device[0].mac_address,
      initialization,
      disk[0].import_from,
    ]
  }
}
