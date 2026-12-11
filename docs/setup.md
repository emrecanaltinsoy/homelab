# Setup

Back to [README](../README.md). Next: [Deploy](deploy.md).

## Layout

Stacks on the `servarr` VM (VM 104, `<servarr-ip>`). The arr, Plex, Jellyfin, Seerr and Maintainerr stacks now run on TrueNAS (see [TrueNAS](truenas.md)). Pulse stays on servarr. The stopped copies of the old stacks stay on servarr until the cleanup:

```bash
/docker/homelab            # compose + .env per stack, written by Ansible
├── media
│   └── arr                # compose.yml, .env, compose.gluetun.yml; app configs
└── pulse                  # compose.yml (data: pulse-data/)

/docker/plex               # compose.yml, .env (data: plex/, tautulli/, overseer/)
/docker/jellyfin           # compose.yml, .env (data: config/)

/data                      # CIFS share from the media LXC (<media-ip>)
├── downloads
├── movies
├── music
└── shows
```

Stacks keep their existing data directories. Ansible only writes `compose.yml` and `.env` in each stack directory.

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
