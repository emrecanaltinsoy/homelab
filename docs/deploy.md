# Deploy

Back to [README](../README.md). Previous: [Setup](setup.md). Next: [Proxmox (OpenTofu)](infra.md).

## Running the playbook

Inventory is in `ansible/inventory/pve.yml`: `servarr` (VM 104) and `media` (LXC 100, runs Samba). Roles that need sudo (`bootstrap`, `samba`) must be run with `-K`. To run one host only, use `--limit media`:

```bash
ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml --check --diff -K   # preview
ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml -K                  # apply
```

Plays run in this order: `bootstrap` (servarr), `pulse`, `hermes`, `arr_keys` (fresh installs only), `arr`, `arr_wiring` (only with `-e wire_apps=true`, see [Apps](apps.md)), `plex`, `jellyfin`, `media_first_run` (fresh installs only), and `samba` (media LXC).

A new container needs a one-time bootstrap (creates the admin user). Run `ansible/lxc-bootstrap.yml` with `--limit <new-host>` before `site.yml`: as root with `-e ansible_user=root` on a new container, or as the admin user with `-K` on an existing one. See [Proxmox](infra.md#fresh-host). It isn't part of `site.yml`.

## Roles

| Role | Stack | Notes |
|------|-------|-------|
| `bootstrap` | servarr | User, SSH key, Docker (if missing), base packages, QuickSync drivers, Samba credentials, `/data` CIFS entry |
| `pulse` | `pulse/compose.yml` | Data kept in `/docker/homelab/pulse/pulse-data` |
| `hermes` | `hermes/compose.yml` | Env from `hermes/.env.sops`. No Docker socket mounted |
| `arr_keys` | arr config files | Writes each app's `config.xml` (and Bazarr's `config.yaml`) with its API key, only on fresh installs |
| `arr` | `media/arr/` | Checks `/data` is CIFS before starting |
| `arr_wiring` | arr APIs | Root folders, download clients, and Prowlarr links. See [Apps](apps.md) |
| `plex` | `media/plex/compose.yml` | Tautulli stays off (see below) |
| `jellyfin` | `media/jellyfin/compose.yml` | |
| `samba` | media LXC (100), not a compose stack | Serves `/data` only. Sets the top level of `/data` to the admin user (not recursive). Password from `ansible/secrets/smb.env.sops` |
| `media_first_run` | Jellyfin and Seerr APIs | Fresh installs only: Jellyfin wizard, admin, libraries (Movies, Shows, Music under `/data`), and Seerr's first admin and initialize. Each step checks first. Logins from `ansible/secrets/apps.env.sops` |
| `container_bootstrap` | containers (media, network, gitea, homepage) | Creates the admin user. Run once per container with `ansible/lxc-bootstrap.yml --limit <host>`, not part of `site.yml`. See [Proxmox](infra.md#fresh-host) |
| `homepage` | homepage LXC (107), compose stack in `/opt/homepage` | Docker, and the pinned Homepage image. Machines and services are generated from the inventory and `roles/homepage/vars/main.yml`. Runs with `ansible/homepage.yml`, not `site.yml`. See [Apps](apps.md#homepage-lxc-107) |

Before writing files, each role backs up the existing `compose.yml` and `.env` on the host as `*~` files.

## Arr stack and VPN

The arr stack runs without Gluetun by default. To use the VPN:

1. Fill in the VPN values in `media/arr/.env.sops` (WireGuard keys, `VPN_SERVICE_PROVIDER`, `FIREWALL_VPN_INPUT_PORTS`).
2. Run the playbook with `-e vpn_enabled=true`. This adds `compose.gluetun.yml`, and the wiring uses `gluetun` as the host name for qBittorrent and Prowlarr.

The role default is in `ansible/roles/arr/vars/main.yml`.

## Tautulli

Tautulli is defined in `media/plex/compose.yml` behind the `tautulli` profile, so it doesn't start with the playbook. Start it on the server with:

```bash
cd /docker/plex && docker compose --profile tautulli up -d
```

## Hermes auth

The Hermes dashboard runs from the playbook, but the API (port 8642) and Telegram bot need Copilot auth. `OPENAI_API_KEY` is empty in `hermes/.env` on purpose. Hermes rejects classic and fine-grained personal access tokens for Copilot, so use its OAuth login on the server:

```bash
docker exec -it hermes hermes model
```

Pick the Copilot provider and follow the device-code prompt. This is one of the manual steps in [Apps](apps.md).

## Adding a new stack

See the [README](../README.md#adding-a-new-stack).
