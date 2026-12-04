# One-time import of the existing servarr VM. Safe to keep; Tofu ignores it after import.
import {
  to = proxmox_virtual_environment_vm.servarr
  id = "pve/104"
}

# Media LXC (container 100).
import {
  to = proxmox_virtual_environment_container.media
  id = "pve/100"
}
