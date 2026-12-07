resource "proxmox_virtual_environment_vm" "homeassistant" {
  node_name = var.pve_node
  vm_id     = var.homeassistant_vm_id
  name      = "homeassistant"
  on_boot   = true
  started   = true

  startup {
    order = 5
  }

  cpu {
    cores = var.vm_sizes.homeassistant.cores
    type  = "x86-64-v2-AES" # matches the community script default
  }

  memory {
    dedicated = var.vm_sizes.homeassistant.memory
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
    size         = var.vm_sizes.homeassistant.disk_size
    discard      = "on"
    ssd          = true
    # Used only when VM 105 is created from scratch. The image is prepared on the PVE host
    # by ansible/pve-haos.yml (the provider can't decompress .xz).
    import_from = "local:import/haos_ova-${var.haos_version}.qcow2"
  }

  scsi_hardware = "virtio-scsi-pci"

  network_device {
    bridge = var.bridge
    model  = "virtio"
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
      network_device[0].mac_address,
    ]
  }
}
