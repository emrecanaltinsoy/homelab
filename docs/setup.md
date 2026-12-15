# Setup

Back to [README](../README.md). Next: [Deploy](deploy.md).

## Layout

The media stacks run on TrueNAS (arr, Plex, Jellyfin, Seerr, Maintainerr), see [TrueNAS](truenas.md). Pulse runs on its own LXC (106, `<pulse-ip>`). Homarr is a test dashboard on LXC 108 (`<homarr-ip>`).

On the pulse LXC:

```bash
/docker/homelab/pulse      # compose.yml, pulse-data/ (the Pulse encryption key lives here)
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

On the pulse, homarr, network, gitea and homepage LXCs:

- SSH key login for the admin user (`emrecan`), set up by `ansible/lxc-bootstrap.yml`
- Docker and Docker Compose (the `docker` role installs them if missing)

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

The encrypted files in `ansible/secrets/` (`arr.env.sops`, `apps.env.sops`) are edited the same way. The app logins are listed in [Apps](apps.md).
