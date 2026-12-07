# One LXC container. Every container gets the same guards: prevent_destroy, and the
# attributes that only matter at creation are ignored after import.
resource "proxmox_virtual_environment_container" "this" {
  node_name     = var.node_name
  vm_id         = var.vm_id
  unprivileged  = var.unprivileged
  started       = true
  start_on_boot = var.start_on_boot

  startup {
    order      = var.startup_order
    up_delay   = var.startup_up_delay
    down_delay = null
  }

  cpu {
    cores = var.cores
  }

  memory {
    dedicated = var.memory
    swap      = var.swap
  }

  features {
    nesting = var.nesting
    keyctl  = var.keyctl
  }

  disk {
    datastore_id = var.disk_datastore
    size         = var.disk_size
  }

  dynamic "mount_point" {
    for_each = var.mount_points
    content {
      volume = mount_point.value.volume
      path   = mount_point.value.path
      size   = mount_point.value.size
      backup = mount_point.value.backup
    }
  }

  network_interface {
    name        = "eth0"
    bridge      = var.bridge
    mac_address = var.mac_address
    firewall    = var.firewall
  }

  # Used only when the container is created from scratch. Imported containers ignore it.
  operating_system {
    template_file_id = var.template_file_id
    type             = "debian"
  }

  initialization {
    hostname = var.hostname
    user_account {
      password = var.root_password
      keys     = var.root_ssh_keys
    }
    ip_config {
      ipv4 {
        address = var.ip_address
      }
    }
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      initialization,
      operating_system,
      console,
      tags,
      description,
      network_interface[0].mac_address,
    ]
  }
}
