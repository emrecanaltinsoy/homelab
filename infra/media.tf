# Media LXC (container 100): Samba server for /data. Matches `pct config 100`.
# DHCP address is set by the router (reservation for the MAC below), so the
# initialization block is ignored.
resource "proxmox_virtual_environment_container" "media" {
  node_name    = "pve"
  vm_id        = 100
  unprivileged = true
  started      = true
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

  disk {
    datastore_id = "local-lvm"
    size         = 32
  }

  mount_point {
    volume = "vault:subvol-100-disk-0"
    path   = "/data"
    size   = "700G"
    backup = false # 700G media share; not part of the VM/LXC backup
  }

  mount_point {
    volume = "local-lvm:vm-100-disk-1"
    path   = "/docker"
    size   = "40G"
    backup = true
  }

  network_interface {
    name        = "eth0"
    bridge      = "vmbr0"
    mac_address = "BC:24:11:33:9C:59"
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
