# servarr VM (VM 104). Matches the config on PVE as of the initial import.
# Fields the API token can't manage (hostpci, which needs root@pam) and
# fields Proxmox generates (uuid, vmgenid, disk ids) are ignored.
resource "proxmox_virtual_environment_vm" "servarr" {
  node_name = "pve"
  vm_id     = 104
  name      = "servarr"
  on_boot   = true

  started = true

  startup {
    order      = 2
    up_delay   = 60
    down_delay = null
  }

  cpu {
    cores = 4
    type  = "x86-64-v2-AES"
  }

  memory {
    dedicated = 8192
  }

  bios = "seabios" # live VM has no bios line in qm config, so it boots with SeaBIOS

  efi_disk {
    datastore_id      = "local-lvm"
    file_format       = "raw"
    type              = "4m"
    pre_enrolled_keys = true
  }

  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    size         = 50
    iothread     = true
  }

  scsi_hardware = "virtio-scsi-single"

  network_device {
    bridge      = "vmbr0"
    model       = "virtio"
    mac_address = "BC:24:11:83:2B:A4"
    firewall    = true
  }

  operating_system {
    type = "l26"
  }

  lifecycle {
    # Guard against accidental destroy. Remove only for a deliberate rebuild.
    prevent_destroy = true
    ignore_changes = [
      hostpci,
      tags,
      initialization,
    ]
  }
}
