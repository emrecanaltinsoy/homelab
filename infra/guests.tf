# Community-script guests, imported as-is. Attributes Tofu can't set (root-only raw LXC
# config, USB passthrough, the HTML description) are ignored, so the plan stays clean.

# Network (LXC 101): privileged Debian container. USB serial devices are raw lxc.* lines
# in its config, which the provider doesn't model, so they're left alone.
resource "proxmox_virtual_environment_container" "network" {
  node_name     = var.pve_node
  vm_id         = 101
  unprivileged  = false
  started       = true
  start_on_boot = true

  startup {
    order = 4
  }

  cpu {
    cores = 1
  }

  memory {
    dedicated = 1024
    swap      = 512
  }

  features {
    nesting = true
  }

  disk {
    datastore_id = var.container_storage
    size         = 4
  }

  network_interface {
    name        = "eth0"
    bridge      = var.bridge
    mac_address = "BC:24:11:75:99:D3"
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      initialization,
      operating_system,
      console,
      tags,
      description,
    ]
  }
}

# Gitea (LXC 103): unprivileged, with a 50G data volume on the vault pool.
resource "proxmox_virtual_environment_container" "gitea" {
  node_name     = var.pve_node
  vm_id         = 103
  unprivileged  = true
  started       = true
  start_on_boot = true

  startup {
    order = 5
  }

  cpu {
    cores = 1
  }

  memory {
    dedicated = 1024
    swap      = 512
  }

  features {
    nesting = true
    keyctl  = true
  }

  disk {
    datastore_id = var.container_storage
    size         = 8
  }

  mount_point {
    volume = "vault:subvol-103-disk-0"
    path   = "/gitea"
    size   = "50G"
    backup = true
  }

  network_interface {
    name        = "eth0"
    bridge      = var.bridge
    mac_address = "BC:24:11:E9:BD:42"
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      initialization,
      operating_system,
      console,
      tags,
      description,
    ]
  }
}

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
