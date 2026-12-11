# Setup

Back to [README](../README.md). Next: [Deploy](deploy.md).

## Layout

The media stacks run on TrueNAS (arr, Plex, Jellyfin, Seerr, Maintainerr), see [TrueNAS](truenas.md). Servarr (VM 104, `<servarr-ip>`) runs Pulse only, plus the stopped copies of the old stacks until the cleanup.

On servarr:

```bash
/docker/homelab/pulse      # compose.yml, .env, pulse-data/
/docker/homelab/media/arr  # old stack, stopped (remove after the cleanup)
/docker/plex               # old stack, stopped
/docker/jellyfin           # old stack, stopped
```

On TrueNAS (`<truenas-ip>`), pool datasets:

```bash
/mnt/apps/homelab          # apps dataset: compose.yml, .env and app configs per stack
├── media/arr
├── plex
└── jellyfin

/mnt/media/data            # media dataset, mounted in every stack as /data
├── downloads
├── movies
├── music
└── shows
```

Ansible writes `compose.yml` and `.env` in each stack folder on TrueNAS. The app configs and data stay where they are.

## Requirements

On the control machine:

- `ansible`
- `sops` and `age`
- `tofu` (OpenTofu), for the [Proxmox](infra.md) part
- The `community.docker` and `ansible.posix` collections: `ansible-galaxy collection install community.docker ansible.posix`
- Your age private key at `~/.config/sops/age/keys.txt`. Keep a backup in a password manager.

On `servarr`:

- SSH key login for the Ansible user (`emrecan`)
- Docker and Docker Compose (the bootstrap role installs them if missing)
- `/data` as an automounted CIFS share in `/etc/fstab` (the bootstrap role writes this). Only needed for the old servarr stacks until the cleanup. Pulse doesn't use it.

On the media LXC (100):

- SSH key login for `emrecan`, and passwordless sudo is not required (the playbook asks with `-K`)
- On a fresh container, `ansible/lxc-bootstrap.yml` creates `emrecan` (see [Proxmox](infra.md#creating-the-media-lxc-from-scratch))

## Secrets

Each stack with secrets has an encrypted `.env.sops` file in the repo. Plaintext `.env` files are gitignored and never committed. `.sops.yaml` holds the public key (the private key stays on your machine).

Edit a stack's env:

```bash
export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
sops --decrypt --input-type dotenv --output-type dotenv media/arr/.env.sops > media/arr/.env
# edit media/arr/.env
sops --encrypt --filename-override media/arr/.env.sops --input-type dotenv --output-type dotenv media/arr/.env > media/arr/.env.sops
rm media/arr/.env
```

The encrypted files in `ansible/secrets/` (`smb.env.sops`, `arr.env.sops`, `apps.env.sops`) are edited the same way. The app logins are listed in [Apps](apps.md).
