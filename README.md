# Homelab

Docker stacks for the homelab, deployed with Ansible. Secrets are encrypted with sops and age. Proxmox guests will be managed with OpenTofu (not yet implemented).

## Layout

Stacks on the `servarr` VM (VM 104, `192.168.1.130`):

```bash
/docker/homelab            # compose + .env per stack, written by Ansible
├── hermes                 # compose.yml, .env (data: ~/.hermes)
├── media
│   └── arr                # compose.yml, .env, compose.gluetun.yml; app configs
└── pulse                  # compose.yml (data: pulse-data/)

/docker/plex               # compose.yml, .env (data: plex/, tautulli/, overseer/)
/docker/jellyfin           # compose.yml, .env (data: config/)

/data                      # CIFS share from the media LXC (192.168.1.129)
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
- The `community.docker` collection: `ansible-galaxy collection install community.docker`
- Your age private key at `~/.config/sops/age/keys.txt`. Keep a backup in a password manager.

On `servarr`:

- SSH key login for the Ansible user (`emrecan`)
- Docker and Docker Compose
- `/data` set up as an automounted CIFS share in `/etc/fstab`. Playbooks fail if it isn't CIFS.

## Secrets

Each stack with secrets has an encrypted `.env.sops` file in the repo. Plaintext `.env` files are gitignored and never committed. `.sops.yaml` holds the public key.

Edit a stack's env:

```bash
export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
sops --decrypt --input-type dotenv --output-type dotenv media/arr/.env.sops > media/arr/.env
# edit media/arr/.env
sops --encrypt --filename-override media/arr/.env.sops --input-type dotenv --output-type dotenv media/arr/.env > media/arr/.env.sops
rm media/arr/.env
```

## Deploy

Inventory is in `ansible/inventory.yml`. The playbook deploys all stacks:

```bash
ansible-playbook -i ansible/inventory.yml ansible/site.yml --check --diff   # preview
ansible-playbook -i ansible/inventory.yml ansible/site.yml                  # apply
```

Roles in `ansible/roles/`:

| Role | Stack | Notes |
|------|-------|-------|
| `pulse` | `pulse/compose.yml` | Data kept in `/docker/homelab/pulse/pulse-data` |
| `hermes` | `hermes/compose.yml` | Env from `hermes/.env.sops`. No Docker socket mounted |
| `arr` | `media/arr/` | Checks `/data` is CIFS before starting |
| `plex` | `media/plex/compose.yml` | Tautulli stays off (see below) |
| `jellyfin` | `media/jellyfin/compose.yml` | |

Before writing files, each role backs up the existing `compose.yml` and `.env` on the host as `*~` files.

### Arr stack and VPN

The arr stack runs without Gluetun by default. To use the VPN, set `vpn_enabled: true` in `ansible/roles/arr/vars/main.yml` (or pass `-e vpn_enabled=true`). That adds `compose.gluetun.yml`. The VPN values in `media/arr/.env` (WireGuard keys, `VPN_SERVICE_PROVIDER`, `FIREWALL_VPN_INPUT_PORTS`) must be filled in first.

### Tautulli

Tautulli is defined in `media/plex/compose.yml` behind the `tautulli` profile, so it doesn't start with the playbook. Start it on the server with:

```bash
cd /docker/plex && docker compose --profile tautulli up -d
```

### Hermes auth

The Hermes dashboard runs from the playbook, but the API (port 8642) and Telegram bot need Copilot auth. `OPENAI_API_KEY` is empty in `hermes/.env` on purpose. Hermes rejects classic and fine-grained personal access tokens for Copilot, so use its OAuth login on the server:

```bash
docker exec -it hermes hermes model
```

Pick the Copilot provider and follow the device-code prompt.

## Adding a new stack

1. Add `<name>/compose.yml` (and `.env.sops` if it needs secrets).
2. Add a role in `ansible/roles/<name>/` that copies the compose file and writes the decrypted env to the host.
3. Add the role to `ansible/site.yml`.
