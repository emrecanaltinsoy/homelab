# Home Assistant OS (VM 105): OVMF VM. The USB passthrough (usb0) needs root@pam, so the
# token can't manage it.
resource "proxmox_virtual_environment_vm" "homeassistant" {
  node_name = var.pve_node
  vm_id     = 105
  name      = "homeassistant"
  on_boot   = true
  started   = true

  startup {
    order = 5
  }

  cpu {
    cores = 2
  }

  memory {
    dedicated = 4096
  }

  bios    = "ovmf"
  machine = "q35"

  efi_disk {
    datastore_id      = var.vm_storage
    file_format       = "raw"
    type              = "4m"
    pre_enrolled_keys = false
  }

  disk {
    datastore_id = var.vm_storage
    interface    = "scsi0"
    size         = 32
    discard      = "on"
    ssd          = true
  }

  scsi_hardware = "virtio-scsi-pci"

  network_device {
    bridge      = var.bridge
    model       = "virtio"
    mac_address = "02:29:AE:FD:AB:22"
  }

  agent {
    enabled = true
  }

  tablet_device = false # live VM has tablet: 0

  serial_device {
    device = "socket"
  }

  operating_system {
    type = "l26"
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      usb,
      initialization,
      tags,
      description,
      disk[0].import_from,
    ]
  }
}
