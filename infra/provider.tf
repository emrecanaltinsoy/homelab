# Credentials come from infra/.env.sops (PROXMOX_VE_ENDPOINT, PROXMOX_VE_API_TOKEN).
# Run with: sops exec-env infra/.env.sops 'tofu -chdir=infra plan'
provider "proxmox" {
  insecure = true # self-signed certificate on the PVE host
}
