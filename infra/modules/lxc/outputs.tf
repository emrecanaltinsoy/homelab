output "vm_id" {
  description = "Container ID."
  value       = proxmox_virtual_environment_container.this.vm_id
}

output "hostname" {
  description = "Container hostname."
  value       = var.hostname
}

output "mac_address" {
  description = "MAC address PVE assigned to the NIC."
  value       = proxmox_virtual_environment_container.this.network_interface[0].mac_address
}
