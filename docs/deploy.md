# Deploy

Back to [README](../README.md). Previous: [Setup](setup.md). Next: [Proxmox (OpenTofu)](infra.md).

## Running the playbook

Inventory is in `ansible/inventory/pve.yml`: the Proxmox guests (pulse, homarr, network, gitea, homepage, homeassistant). The TrueNAS stacks use their own inventory, `ansible/inventory/truenas.yml`. Roles that need sudo must be run with `-K`. To run one host only, use `--limit pulse`:

```bash
ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml --check --diff -K   # preview
ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml -K                  # apply
```

Plays run in this order: `pulse` (pulse LXC), `network` (network LXC), then `gitea` (gitea LXC).

The arr, Plex, Jellyfin, Seerr, Maintainerr and Tailscale stacks run on TrueNAS. Deploy and wire them with `ansible/truenas.yml`, see [TrueNAS](truenas.md#stack-preparation).

## TrueNAS stacks

The TrueNAS stacks have their own playbook. It prepares the stacks (folders, compose files, `.env`) and doesn't start them. Use the TrueNAS inventory, which is gitignored (see [TrueNAS](truenas.md#setup)):

```bash
ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K --check --diff   # preview
ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K                  # apply
```

The `truenas_stacks` role is in `ansible/roles/truenas_stacks/`. Its paths and IDs are in its `vars/main.yml`.

Each run prepares the stacks. These options add one step per run:

| Option | What it does |
|--------|--------------|
| `-e truenas_start=arr\|plex\|jellyfin\|maintainerr\|tailscale` | Start one stack. Check it before the next |
| `-e first_run=true` | Jellyfin wizard, libraries and Seerr setup. Fresh installs only |
| `-e wire_apps=true` | Wire the apps through their APIs |
| `-e vpn_enabled=true` | Run the arr stack with Gluetun |

The full fresh-install sequence is in [TrueNAS](truenas.md#fresh-install), and `scripts/fresh-host/20_truenas_stacks.sh` runs it step by step.

A new container needs a one-time bootstrap (creates the admin user). Run `ansible/lxc-bootstrap.yml` with `--limit <new-host>` before `site.yml`: as root with `-e ansible_user=root` on a new container, or as the admin user with `-K` on an existing one. See [Proxmox](infra.md#fresh-host). It isn't part of `site.yml`.

## Roles

| Role | Stack | Notes |
|------|-------|-------|
| `docker` | pulse, homarr, homepage, network LXCs | Docker and Compose from the Debian repository, if missing. Used as a dependency by the roles below |
| `pulse` | pulse LXC (106), `pulse/compose.yml` | Data kept in `/docker/homelab/pulse/pulse-data` |
| `homarr` | homarr LXC (108), compose stack in `/opt/homarr` | Test dashboard. The secret key is written to `.env` once and never replaced. Runs with `ansible/homarr.yml` |
| `truenas_stacks` | `media/arr`, `media/plex`, `media/jellyfin`, `tailscale` on TrueNAS | Prepares folders, compose files and `.env` under `/mnt/apps/homelab`, with `PUID`/`PGID` 568 and `DATA_DIR`. Doesn't start the stacks. Run with `ansible/truenas.yml`, see [TrueNAS](truenas.md) |
| `arr_keys` | TrueNAS arr config files | Writes each app's `config.xml` (and Bazarr's `config.yaml`) with its API key, only where the file is missing. Runs on every `truenas.yml` run, so it only does something on a fresh install |
| `media_first_run` | Jellyfin and Seerr APIs on TrueNAS | Fresh installs only (`-e first_run=true`, after both are up): Jellyfin wizard, admin, libraries under `/data`, Seerr's first sign-in. Each step checks first. Logins from `ansible/secrets/apps.env.sops` |
| `arr_wiring` | arr APIs on TrueNAS | Root folders, download clients, and Prowlarr links. Run from `ansible/truenas.yml` with `-e wire_apps=true`. See [Apps](apps.md) |
| `maintainerr_wiring` | Maintainerr API on TrueNAS | Plex (TrueNAS address) as the media server, Sonarr and Radarr connections. Run from `ansible/truenas.yml` with `-e wire_apps=true`. See [Apps](apps.md#maintainerr) |
| `network` | network LXC (101), compose stack in `/docker/network` | Docker if missing, NPM data folders (never overwritten), Tailscale state folder, IP forwarding, the NPM and Tailscale stack, and the Cloudflare credentials. See [Apps](apps.md#network-lxc-101) |
| `container_bootstrap` | containers (pulse, homarr, network, gitea, homepage) | Creates the admin user. Run once per container with `ansible/lxc-bootstrap.yml --limit <host>`, not part of `site.yml`. See [Proxmox](infra.md#fresh-host) |
| `homepage` | homepage LXC (107), compose stack in `/opt/homepage` | Docker, and the pinned Homepage image. Machines and services are generated from the inventory and `roles/homepage/vars/main.yml`. Runs with `ansible/homepage.yml` and both inventories (`-i pve.yml -i truenas.yml`), not `site.yml`. See [Apps](apps.md#homepage-lxc-107) |

Before writing files, each role backs up the existing `compose.yml` and `.env` on the host as `*~` files.


## Arr stack and VPN

The arr stack on TrueNAS runs without Gluetun by default. To use the VPN:

1. Fill in the VPN values in `media/arr/.env.sops` (WireGuard keys, `VPN_SERVICE_PROVIDER`, `FIREWALL_VPN_INPUT_PORTS`).
2. Run `ansible/truenas.yml` with `-e vpn_enabled=true`. This adds `compose.gluetun.yml`, and the wiring uses `gluetun` as the host name for qBittorrent and Prowlarr.

The role default is in `ansible/roles/truenas_stacks/vars/main.yml`.

## Tautulli

Tautulli is defined in `media/plex/compose.yml` behind the `tautulli` profile, so it doesn't start with the playbook. Start it on TrueNAS with:

```bash
cd /mnt/apps/homelab/plex && sudo docker compose --profile tautulli up -d
```


## Updating

`ansible/update.yml` updates apt packages on pulse, homarr, network, gitea and homepage. It pulls and recreates the Docker stacks on pulse (Pulse), homarr, TrueNAS (arr, Plex, Jellyfin), network and homepage. The TrueNAS part needs the TrueNAS inventory too. Run it by hand from the repo root:

```bash
ansible-playbook -i ansible/inventory/pve.yml -i ansible/inventory/truenas.yml ansible/update.yml -K --check   # dry run (Docker pulls are skipped)
ansible-playbook -i ansible/inventory/pve.yml -i ansible/inventory/truenas.yml ansible/update.yml -K
```

- It never reboots on its own. A host that needs one is reported. Add `-e update_reboot=true --limit <host>` to reboot it.
- It prints the Docker images that changed on each host, so you can see what moved.
- Images use `latest`, so a new version can break an app. Take a snapshot or a vzdump first, and check the apps afterwards (see [Apps](apps.md#tested-versions)).
- `--limit pulse` runs one host. Gitea (103) is a native install and only gets apt.

The same playbook runs through two scripts:

```bash
scripts/update.sh --check            # dry run, all hosts
scripts/update.sh pulse network      # update only these hosts
scripts/reboot.sh pulse            # update pulse, then reboot it if it needs one
```

`reboot.sh` takes one or more hosts. It reboots a host only when that host reports a pending reboot.

## Adding a new stack

See the [README](../README.md#adding-a-new-stack).
