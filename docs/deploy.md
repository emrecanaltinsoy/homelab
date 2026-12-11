# Deploy

Back to [README](../README.md). Previous: [Setup](setup.md). Next: [Proxmox (OpenTofu)](infra.md).

## Running the playbook

Inventory is in `ansible/inventory/pve.yml`: `servarr` (VM 104) and `media` (LXC 100, runs Samba). Roles that need sudo (`bootstrap`, `samba`) must be run with `-K`. To run one host only, use `--limit media`:

```bash
ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml --check --diff -K   # preview
ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml -K                  # apply
```

Plays run in this order: `bootstrap` (servarr), `pulse`, `arr_keys` (fresh installs only), `arr`, `plex`, `jellyfin`, `media_first_run` (fresh installs only), and `samba` (media LXC).

> **Don't run `site.yml` until the old servarr plays are removed.** The `arr`, `plex` and `jellyfin` plays here start the old servarr stacks again, next to the TrueNAS ones. They're kept only as the rollback path. Remove them after the verification period (see [TrueNAS](truenas.md#after-cutover)).

## TrueNAS stacks

The TrueNAS stacks have their own playbook. It prepares the stacks (folders, compose files, `.env`) and doesn't start them. Use the TrueNAS inventory, which is gitignored (see [TrueNAS](truenas.md#setup-done)):

```bash
ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K --check --diff   # preview
ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K                  # apply
```

The `truenas_stacks` role is in `ansible/roles/truenas_stacks/`. Its paths and IDs are in its `vars/main.yml`. Start the stacks only at the cutover (see [TrueNAS](truenas.md#cutover-planned)).

A new container needs a one-time bootstrap (creates the admin user). Run `ansible/lxc-bootstrap.yml` with `--limit <new-host>` before `site.yml`: as root with `-e ansible_user=root` on a new container, or as the admin user with `-K` on an existing one. See [Proxmox](infra.md#fresh-host). It isn't part of `site.yml`.

## Roles

| Role | Stack | Notes |
|------|-------|-------|
| `bootstrap` | servarr | User, SSH key, Docker (if missing), base packages, QuickSync drivers, Samba credentials, `/data` CIFS entry |
| `pulse` | `pulse/compose.yml` | Data kept in `/docker/homelab/pulse/pulse-data` |
| `arr_keys` | arr config files | Writes each app's `config.xml` (and Bazarr's `config.yaml`) with its API key, only on fresh installs |
| `arr` | `media/arr/` | Old servarr stack. Checks `/data` is CIFS before starting. Remove after the cutover, see the warning above |
| `truenas_stacks` | `media/arr`, `media/plex`, `media/jellyfin` on TrueNAS | Prepares folders, compose files and `.env` under `/mnt/apps/homelab`, with `PUID`/`PGID` 568 and `DATA_DIR`. Doesn't start the stacks. Run with `ansible/truenas.yml`, see [TrueNAS](truenas.md) |
| `arr_wiring` | arr APIs on TrueNAS | Root folders, download clients, and Prowlarr links. Run from `ansible/truenas.yml` with `-e wire_apps=true`. See [Apps](apps.md) |
| `maintainerr_wiring` | Maintainerr API on TrueNAS | Plex (TrueNAS address) as the media server, Sonarr and Radarr connections. Run from `ansible/truenas.yml` with `-e wire_apps=true`. See [Apps](apps.md#maintainerr) |
| `plex` | `media/plex/compose.yml` | Old servarr stack, see the warning above. Tautulli stays off (see below) |
| `jellyfin` | `media/jellyfin/compose.yml` | Old servarr stack, see the warning above |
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


## Updating

`ansible/update.yml` updates apt packages on servarr, media, network, gitea and homepage, and pulls and recreates the Docker stacks on servarr, network and homepage. Run it by hand from the repo root:

```bash
ansible-playbook -i ansible/inventory/pve.yml ansible/update.yml -K --check   # dry run (Docker pulls are skipped)
ansible-playbook -i ansible/inventory/pve.yml ansible/update.yml -K
```

- It never reboots on its own. A host that needs one is reported. Add `-e update_reboot=true --limit <host>` to reboot it.
- It prints the Docker images that changed on servarr, so you can see what moved.
- Images use `latest`, so a new version can break an app. Take a snapshot or a vzdump first, and check the apps afterwards (see [Apps](apps.md#tested-versions)).
- `--limit servarr` runs one host. The media LXC (100) only needs apt, so it isn't in the Docker plays. Gitea (103) is a native install and only gets apt.

The same playbook runs through two scripts:

```bash
scripts/update.sh --check            # dry run, all hosts
scripts/update.sh servarr network    # update only these hosts
scripts/reboot.sh servarr          # update servarr, then reboot it if it needs one
```

`reboot.sh` takes one or more hosts. It reboots a host only when that host reports a pending reboot.

## Adding a new stack

See the [README](../README.md#adding-a-new-stack).
