# Media LXC (container 100): Samba server for /data. Matches `pct config 100`.
# DHCP address is set by the router (reservation for the MAC below), so the
# initialization block is ignored.
resource "proxmox_virtual_environment_container" "media" {
  node_name     = var.pve_node
  vm_id         = var.media_ct_id
  unprivileged  = true
  started       = true
  start_on_boot = true

  startup {
    order      = 1
    up_delay   = 120
    down_delay = null
  }

  cpu {
    cores = 1
  }

  memory {
    dedicated = 2048
    swap      = 1024
  }

  features {
    nesting = true
  }

  # Used only when the container is created from scratch. The live container was
  # imported, so these are ignored after creation (see lifecycle below). Proxmox sets
  # the password and key for root only; ansible/roles/container_bootstrap creates the
  # admin user from root.
  operating_system {
    template_file_id = proxmox_virtual_environment_download_file.debian_lxc_template.id
    type             = "debian"
  }

  initialization {
    hostname = "media"
    user_account {
      password = var.admin_password
      keys     = [trimspace(file(pathexpand(var.ssh_pubkey_path)))]
    }
    ip_config {
      ipv4 {
        address = "dhcp"
      }
    }
  }

  disk {
    datastore_id = var.container_storage
    size         = 32
  }

  mount_point {
    volume = var.media_volume
    path   = "/data"
    size   = "700G"
    backup = false # 700G media share; not part of the VM/LXC backup
  }

  mount_point {
    volume = var.docker_volume
    path   = "/docker"
    size   = "40G"
    backup = true
  }

  network_interface {
    name        = "eth0"
    bridge      = var.bridge
    mac_address = var.media_mac
    firewall    = true
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      initialization,
      operating_system,
      console,
      tags,
    ]
  }
}
