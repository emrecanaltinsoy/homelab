# Host-specific values for this Proxmox node. Defaults match the current setup.
# On a new machine, check each one (see the README, "New host checklist").

variable "pve_node" {
  description = "Proxmox node name (shown in the PVE UI, and used in the import IDs)."
  type        = string
  default     = "pve"
}

variable "bridge" {
  description = "Linux bridge for guest NICs. The LAN is on this bridge."
  type        = string
  default     = "vmbr0"
}

variable "vm_storage" {
  description = "Storage for VM disks (LVM-thin)."
  type        = string
  default     = "local-lvm"
}

variable "container_storage" {
  description = "Storage for the media LXC's root disk (LVM-thin)."
  type        = string
  default     = "local-lvm"
}

variable "media_storage" {
  description = "ZFS pool with the 700G media volume (mounted at /data in LXC 100)."
  type        = string
  default     = "vault"
}

variable "media_volume" {
  description = "Existing volume for /data in LXC 100 (on media_storage)."
  type        = string
  default     = "vault:subvol-100-disk-0"
}

variable "fresh_host" {
  description = "Set true on a new Proxmox host. Skips the imports for machines that only exist on the live host, and creates new data volumes (media and gitea) on vault. Leave false on the live host."
  type        = bool
  default     = false
}

variable "gitea_data_volume" {
  description = "Data volume for /gitea in LXC 103. The default is the existing volume. On a fresh host, use \"vault\" so Proxmox allocates a new one."
  type        = string
  default     = "vault:subvol-103-disk-0"
}

variable "docker_volume" {
  description = "Existing volume for /docker in LXC 100 (on container_storage)."
  type        = string
  default     = "local-lvm:vm-100-disk-1"
}

variable "backup_storage_id" {
  description = "Proxmox storage ID for nightly backups."
  type        = string
  default     = "vault-backups"
}

variable "backup_path" {
  description = "Host path of the backup storage (a dataset on the ZFS pool)."
  type        = string
  default     = "/vault/backups"
}

variable "servarr_vm_id" {
  description = "VM ID of servarr."
  type        = number
  default     = 104
}

variable "servarr_mac" {
  description = "MAC address of servarr's NIC. The router reserves its IP (192.168.1.130) for this MAC."
  type        = string
  default     = "BC:24:11:83:2B:A4"
}

variable "media_ct_id" {
  description = "Container ID of the media LXC (Samba)."
  type        = number
  default     = 100
}

variable "media_mac" {
  description = "MAC address of the media LXC's NIC. The router reserves its IP (192.168.1.129) for this MAC."
  type        = string
  default     = "BC:24:11:33:9C:59"
}

variable "admin_user" {
  description = "Linux user created by cloud-init on new VMs (also the Ansible user)."
  type        = string
  default     = "emrecan" # Keep equal to admin_user in ansible/group_vars/all.yml
}

variable "ssh_pubkey_path" {
  description = "Public SSH key added to new VMs."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "admin_password" {
  description = "Password for admin_user on new VMs (needed for sudo, used by the bootstrap role with -K). Set through TF_VAR_admin_password from infra/.env.sops."
  type        = string
  default     = null
  sensitive   = true
}

variable "haos_version" {
  description = "Home Assistant OS release used when VM 105 is created from scratch. Pinned to the live version."
  type        = string
  default     = "18.4"
}

variable "homeassistant_vm_id" {
  description = "VM ID for Home Assistant OS. 105 is the live VM; change it only for a scratch test (use a Tofu workspace, see docs/infra.md)."
  type        = number
  default     = 105
}

variable "homeassistant_mac" {
  description = "MAC address for the Home Assistant NIC. The live VM's MAC is reserved on the router."
  type        = string
  default     = "02:29:AE:FD:AB:22"
}
