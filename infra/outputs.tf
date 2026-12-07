# Guest IDs, IPs, and MACs. The MACs come from PVE (not set in code): reserve each IP on the
# router for its MAC, then run scripts/gen-inventory.sh to write the Ansible inventory.
output "guests" {
  description = "Every guest on this node: type, ID, LAN address (from infra/envs), and the MAC PVE assigned."
  value = {
    servarr = {
      kind = "vm"
      id   = var.servarr_vm_id
      ip   = var.servarr_ip
      mac  = proxmox_virtual_environment_vm.servarr.network_device[0].mac_address
    }
    homeassistant = {
      kind = "vm"
      id   = var.homeassistant_vm_id
      ip   = var.homeassistant_ip
      mac  = proxmox_virtual_environment_vm.homeassistant.network_device[0].mac_address
    }
    media = {
      kind = "lxc"
      id   = var.media_ct_id
      ip   = var.media_ip
      mac  = module.media.mac_address
    }
    network = {
      kind = "lxc"
      id   = var.network_ct_id
      ip   = var.network_ip
      mac  = module.network.mac_address
    }
    gitea = {
      kind = "lxc"
      id   = var.gitea_ct_id
      ip   = var.gitea_ip
      mac  = module.gitea.mac_address
    }
    homepage = {
      kind = "lxc"
      id   = var.homepage_ct_id
      ip   = var.homepage_ip
      mac  = module.homepage.mac_address
    }
  }
}

output "pve_address" {
  description = "Address of the Proxmox host (for Ansible and the backup pull)."
  value       = var.pve_address
}

output "node" {
  description = "Proxmox node name this state describes (checked by scripts/gen-inventory.py)."
  value       = var.pve_node
}

output "backup_path" {
  description = "Host path of the backup storage (pull-backups.sh reads it)."
  value       = var.backup_path
}
