# Per-node values. Copy to infra/envs/<node>.tfvars (gitignored) and fill in:
#   cp infra/envs/example.tfvars infra/envs/<node>.tfvars
# Use the same name for the Tofu workspace: tofu -chdir=infra workspace new <node>
# Then: tofu -chdir=infra plan -var-file=envs/<node>.tfvars
# The MACs are not set here: PVE assigns them (see the guests output).

pve_address = "192.168.1.x"

# LAN addresses. Reserve each one on the router for the MAC from the guests output.
servarr_ip       = "192.168.1.x"
media_ip         = "192.168.1.x"
network_ip       = "192.168.1.x"
gitea_ip         = "192.168.1.x"
homepage_ip      = "192.168.1.x"
homeassistant_ip = "192.168.1.x"

# Host path of the backup storage (a ZFS dataset). Step 1 creates the dataset from it.
backup_path = "/vault/backups"

# Random UUID for the backup job (uuidgen). Keep it the same once the job exists.
backup_job_id = "backup-00000000-0000-0000-0000-000000000000"
