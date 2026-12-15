# Node values. Defaults match the live Proxmox node (pve). A new node sets its own values in
# infra/envs/<node>.tfvars (see infra/envs/example.tfvars). Values with no default must be
# set there; they are not kept in git.

# --- Node and storage ---------------------------------------------------------------------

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
  description = "Storage for container root disks (LVM-thin)."
  type        = string
  default     = "local-lvm"
}

variable "data_pool" {
  description = "ZFS pool for the data volumes (gitea 50G). Used for new volumes on a fresh host."
  type        = string
  default     = "vault"
}

variable "gitea_data_volume" {
  description = "Data volume for /gitea in LXC 103. The default is the existing volume. On a fresh host, the volume is allocated on data_pool."
  type        = string
  default     = "vault:subvol-103-disk-0"
}

variable "gitea_data_size" {
  description = "Size of the /gitea volume in LXC 103."
  type        = string
  default     = "50G"
}

variable "fresh_host" {
  description = "Set true on a new Proxmox host. Skips the imports for machines that only exist on the live host, and creates new data volumes (gitea) on data_pool. Leave false on the live host."
  type        = bool
  default     = false
}

# --- Guest IDs and sizes ------------------------------------------------------------------

variable "network_ct_id" {
  description = "Container ID of the network LXC (Nginx Proxy Manager)."
  type        = number
  default     = 101
}

variable "gitea_ct_id" {
  description = "Container ID of the Gitea LXC."
  type        = number
  default     = 103
}

variable "homeassistant_vm_id" {
  description = "VM ID for Home Assistant OS. 105 is the live VM; change it only for a scratch test (use a Tofu workspace, see docs/infra.md)."
  type        = number
  default     = 105
}

variable "homepage_ct_id" {
  description = "Container ID of the Homepage LXC."
  type        = number
  default     = 107
}

variable "pulse_ct_id" {
  description = "Container ID of the Pulse LXC."
  type        = number
  default     = 106
}

variable "homarr_ct_id" {
  description = "Container ID of the Homarr test LXC."
  type        = number
  default     = 108
}

variable "lxc_sizes" {
  description = "CPU, RAM, swap, and root disk (GB) for each container. Keys: network, gitea, homepage, pulse, homarr."
  type = map(object({
    cores     = number
    memory    = number
    swap      = number
    disk_size = number
  }))
  default = {
    network  = { cores = 1, memory = 1024, swap = 512, disk_size = 8 }
    gitea    = { cores = 1, memory = 1024, swap = 512, disk_size = 8 }
    homepage = { cores = 2, memory = 2048, swap = 512, disk_size = 8 }
    pulse    = { cores = 1, memory = 1024, swap = 512, disk_size = 16 }
    homarr   = { cores = 1, memory = 1024, swap = 512, disk_size = 8 }
  }
}

variable "vm_sizes" {
  description = "CPU, RAM, and disk (GB) for each VM. Keys: homeassistant."
  type = map(object({
    cores     = number
    memory    = number
    disk_size = number
  }))
  default = {
    homeassistant = { cores = 2, memory = 4096, disk_size = 32 }
  }
}

# --- Images and templates -----------------------------------------------------------------

variable "debian_template_file" {
  description = "Debian 12 LXC template file name (on local, vztmpl). Used to create containers from scratch."
  type        = string
  default     = "debian-12-standard_12.12-1_amd64.tar.zst"
}

variable "debian_template_url" {
  description = "Download URL for the Debian 12 LXC template."
  type        = string
  default     = "http://download.proxmox.com/images/system/debian-12-standard_12.12-1_amd64.tar.zst"
}

variable "ubuntu_image_file" {
  description = "Ubuntu cloud image file name (on local, import). No VM uses it at the moment."
  type        = string
  default     = "noble-server-cloudimg-amd64.qcow2"
}

variable "ubuntu_image_url" {
  description = "Download URL for the Ubuntu cloud image."
  type        = string
  default     = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
}

variable "haos_version" {
  description = "Home Assistant OS release used when VM 105 is created from scratch. Pinned to the live version."
  type        = string
  default     = "18.4"
}

# --- Backups ------------------------------------------------------------------------------

variable "backup_storage_id" {
  description = "Proxmox storage ID for nightly backups."
  type        = string
  default     = "vault-backups"
}

variable "backup_path" {
  description = "Host path of the backup storage: a dataset on the ZFS pool (e.g. /vault/backups for vault/backups). No default: set it in infra/envs/<node>.tfvars, because step 1 creates the dataset before Tofu runs."
  type        = string
}

variable "backup_schedule" {
  description = "Schedule of the nightly backup job (Proxmox calendar format)."
  type        = string
  default     = "*-*-* 03:00"
}

variable "backup_guest_ids" {
  description = "Guest IDs included in the nightly backup job (network, gitea, homeassistant, pulse, homarr)."
  type        = list(string)
  default     = ["101", "103", "105", "106", "108"]
}

variable "backup_job_id" {
  description = "ID of the nightly backup job in PVE (backup-<uuid>). Per node: generate one on a new node (uuidgen) and set it in infra/envs/<node>.tfvars."
  type        = string
}

# --- Per node (no default, set in infra/envs/<node>.tfvars) -------------------------------

variable "pve_address" {
  description = "Address of the Proxmox host (used for the Ansible inventory and the backup pull)."
  type        = string
}

variable "pulse_ip" {
  description = "LAN address of the Pulse LXC, for the Ansible inventory. Containers get DHCP. Reserve it on the router for the MAC from the guests output (NPM and Homepage point at it)."
  type        = string
}

variable "homarr_ip" {
  description = "LAN address of the Homarr test LXC, for the Ansible inventory. Containers get DHCP. Reserve it on the router for the MAC from the guests output."
  type        = string
}

variable "network_ip" {
  description = "LAN address of the network LXC. Reserve it on the router for the MAC from the guests output."
  type        = string
}

variable "gitea_ip" {
  description = "LAN address of the Gitea LXC. Reserve it on the router for the MAC from the guests output."
  type        = string
}

variable "homepage_ip" {
  description = "LAN address of the Homepage LXC. Reserve it on the router for the MAC from the guests output."
  type        = string
}

variable "homeassistant_ip" {
  description = "LAN address of Home Assistant OS. Reserve it on the router for the MAC from the guests output."
  type        = string
}

# --- Access -------------------------------------------------------------------------------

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
  description = "Password for admin_user on new VMs (needed for sudo with -K). Set through TF_VAR_admin_password from infra/.env.sops."
  type        = string
  default     = null
  sensitive   = true
}
