# Inputs for one LXC container. Each container has its own file (media.tf, network.tf, ...) with the values for that machine.

variable "node_name" {
  description = "Proxmox node name."
  type        = string
}

variable "vm_id" {
  description = "Container ID."
  type        = number
}

variable "hostname" {
  description = "Hostname inside the container (used only when the container is created)."
  type        = string
}

variable "unprivileged" {
  description = "Unprivileged container. Changing this on an existing container forces a rebuild."
  type        = bool
  default     = true
}

variable "cores" {
  description = "vCPU cores."
  type        = number
  default     = 1
}

variable "memory" {
  description = "Memory in MB."
  type        = number
}

variable "swap" {
  description = "Swap in MB."
  type        = number
  default     = 512
}

variable "startup_order" {
  description = "Boot order (lower starts first)."
  type        = number
}

variable "startup_up_delay" {
  description = "Seconds to wait after this container starts, before the next one. Null for none."
  type        = number
  default     = null
}

variable "nesting" {
  description = "Enable nesting (needed for Docker inside the container)."
  type        = bool
  default     = true
}

variable "keyctl" {
  description = "Enable keyctl (needed by some Docker workloads)."
  type        = bool
  default     = false
}

variable "disk_datastore" {
  description = "Storage for the root disk."
  type        = string
}

variable "disk_size" {
  description = "Root disk size in GB."
  type        = number
}

variable "mount_points" {
  description = "Extra mount points (existing or new volumes). Volume is a volume ID, or a storage ID to allocate a new one."
  type = list(object({
    volume = string
    path   = string
    size   = string
    backup = bool
  }))
  default = []
}

variable "bridge" {
  description = "Linux bridge for the NIC."
  type        = string
}

variable "mac_address" {
  description = "MAC address of the NIC. Leave null: PVE assigns one on creation (read it from the guests output). Changes after creation are ignored."
  type        = string
  default     = null
}

variable "firewall" {
  description = "Enable the Proxmox firewall on the NIC."
  type        = bool
  default     = false
}

variable "ip_address" {
  description = "IPv4 address for cloud-init on new containers. Imported containers keep their current address."
  type        = string
  default     = "dhcp"
}

variable "template_file_id" {
  description = "Template for new containers (e.g. local:vztmpl/debian-12-standard_....tar.zst). Ignored after creation."
  type        = string
  default     = "local:vztmpl/debian-12-standard_12.12-1_amd64.tar.zst"
}

variable "root_password" {
  description = "Root password for new containers. Ignored after creation."
  type        = string
  default     = null
  sensitive   = true
}

variable "root_ssh_keys" {
  description = "SSH public keys for root on new containers. Ignored after creation."
  type        = list(string)
  default     = []
}

variable "start_on_boot" {
  description = "Start with the host."
  type        = bool
  default     = true
}
