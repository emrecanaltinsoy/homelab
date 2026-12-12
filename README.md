# Homelab

Infrastructure and app stacks for the homelab. Proxmox guests are managed with OpenTofu, Docker stacks with Ansible, and secrets are encrypted with sops and age.

## Documentation

| Doc | What's in it |
|-----|--------------|
| [Setup](docs/setup.md) | Layout on servarr, requirements, secrets with sops |
| [Deploy](docs/deploy.md) | Running the Ansible playbook, roles, VPN, Tautulli |
| [Proxmox (OpenTofu)](docs/infra.md) | Guests managed by Tofu, API token, state, creating servarr |
| [Backup and recovery](docs/backup-recovery.md) | Nightly backups, copying them off the host, restore, rebuild |
| [Apps](docs/apps.md) | App logins, API wiring, changing the qBittorrent password, manual steps |
| [TrueNAS](docs/truenas.md) | Datasets, the media copy from pve, and the move of the media stacks to TrueNAS |
| [New host](docs/new-host.md) | Every value tied to this machine, and the rebuild order |

Start with [Setup](docs/setup.md) if you're new to the repo. When moving to a new machine, go to [New host](docs/new-host.md).

## Repo layout

```
ansible/      Playbook, roles, inventory, group_vars, encrypted secrets
infra/        OpenTofu for Proxmox guests, storage, and backups
media/        Compose files and encrypted env files for the media stacks
network/      Compose file for Nginx Proxy Manager and Tailscale (network LXC 101)
tailscale/    Compose file for Tailscale on TrueNAS
pulse/, media/plex, media/jellyfin, media/arr
              Compose files and encrypted env files for each stack
scripts/      Helper scripts (backup pull, Tofu state backup, qBittorrent password)
docs/         This documentation
```

## Adding a new stack

1. Add `<name>/compose.yml`, plus `.env.sops` if it needs secrets (see [Setup](docs/setup.md)).
2. Add a role in `ansible/roles/<name>/` that copies the compose file and writes the decrypted env to the host.
3. Add the role to `ansible/site.yml`.
4. Document any manual step in [Apps](docs/apps.md), and any new host value in [New host](docs/new-host.md).
