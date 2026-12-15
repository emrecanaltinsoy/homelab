# Apps

Back to [README](../README.md). Previous: [Backup and recovery](backup-recovery.md). Next: [New host](new-host.md).

## App logins

Apps that have their own login get their values from `ansible/secrets/apps.env.sops`. These are used for the first setup. You can change them later with the scripts below or in the app's UI.

| Variables | App | Used by |
|-----------|-----|---------|
| `QBITTORRENT_USERNAME`, `QBITTORRENT_PASSWORD` | qBittorrent | arr download clients, wiring |
| `JELLYFIN_ADMIN_USERNAME`, `JELLYFIN_ADMIN_PASSWORD` | Jellyfin, Seerr | first Jellyfin admin on a fresh install. Seerr signs in with this account |
| `SEERR_ADMIN_EMAIL` | Seerr | email on the Seerr admin account (any address; it doesn't need to be real) |

The arr API keys (`SONARR_API_KEY` and so on) are in `ansible/secrets/arr.env.sops`. On a fresh install, the arr apps are seeded with them. Existing apps keep their own keys, which the wiring reads from each app's `config.xml`.

## Arr API keys

On a fresh install, the `arr_keys` role writes each app's `config.xml` (and Bazarr's `config.yaml`) with its key from `arr.env.sops`, before the app starts. Existing configs are not touched. The live apps use their own keys, which differ from `arr.env.sops`, so that file is not the source for live keys. The Homepage widgets read the live keys from the app configs on TrueNAS. To rotate a live key, change it in the app's UI (Settings → General → Security). Homepage picks it up on the next playbook run.

## API wiring (`arr_wiring`)

The wiring connects the apps through their APIs. It's off by default. The arr stack and Maintainerr run on TrueNAS now, so the wiring runs there:

```bash
ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K -e wire_apps=true
```

It adds:

- **Root folders:** `/data/shows` (Sonarr), `/data/movies` (Radarr), `/data/music` (Lidarr).
- **Download clients:** qBittorrent in Sonarr, Radarr, Lidarr, and Prowlarr. NZBGet has been removed (qBittorrent is the only download client).
- **Prowlarr links:** Sonarr, Radarr, and Lidarr as applications, with full sync.
- **Maintainerr:** Plex as the media server, and Sonarr and Radarr as its arr connections (see [Maintainerr](#maintainerr)).

Each step checks first and only adds what's missing. API keys are read from each app's `config.xml` on the host, so the wiring works on live and rebuilt installs.

Host names: the containers reach each other by container name (`qbittorrent`, `prowlarr`, `sonarr`, and so on) on `servarrnetwork`. With `-e vpn_enabled=true`, qBittorrent and Prowlarr run inside Gluetun, so their host name is `gluetun`.

## Maintainerr

[Maintainerr](https://docs.maintainerr.info) runs in the arr stack (`media/arr/compose.yml`, port 6246, `/data` mounted at the same path as Sonarr and Radarr). It deletes media on rules you set, season deletes included, so the UI has no login: keep it on the LAN.

The `maintainerr_wiring` role (`-e wire_apps=true`) connects it through its settings API:

- **Plex** as the media server. The token is read from Plex's `Preferences.xml` on TrueNAS (`/mnt/apps/homelab/plex/plex/Library/Application Support/Plex Media Server/`). The host is the TrueNAS LAN address, port 32400, plain HTTP. Plex must be signed in first, or the role stops with a message.
- **Sonarr** (`http://sonarr:8989`) and **Radarr** (`http://radarr:7878`). The keys come from each app's `config.xml`, and the role fixes a key that changed.
- **qBittorrent** (`http://qbittorrent:8080`, or `gluetun` with the VPN): the download client, the same instance Sonarr and Radarr use. The login comes from `apps.env.sops`. Deleting download data is off (`maintainerr_qbit_delete_data` in `roles/maintainerr_wiring/vars/main.yml`). Turn it on only if you don't cross-seed.
- **Seerr** (`http://seerr:5055`). The key is read from Seerr's `settings.json` (`main.apiKey`). Seerr must be set up first, or the role stops with a message. The URL and key are written on each run.

Rules and collections stay in the Maintainerr UI. Start a new rule with the action set to *Do nothing*, check the collection, and only then switch it to a delete action. Download-client cleanup is skipped for season deletes, so a season's torrent keeps seeding until removed in qBittorrent.

The image is `latest`. Check the Maintainerr release notes after a pull, as with the other stacks.

## Changing the qBittorrent password

```bash
scripts/set-qbittorrent-password.py
```

qBittorrent runs on TrueNAS, so the script connects there over SSH, using `ansible/inventory/truenas.yml` (or `TRUENAS=user@address`). The script asks for the new password twice. Then it:

1. Logs in to qBittorrent with the current password from sops. On a fresh install, it uses the temporary password from qBittorrent's logs.
2. Sets the new password in qBittorrent.
3. Updates the qBittorrent client in Sonarr, Radarr, Lidarr, and Prowlarr.
4. Re-encrypts the new value into `apps.env.sops`.

It stops before changing anything if the login fails. Run it on a rebuild before the wiring, because Sonarr and Radarr test the client when it's added.


## Rebuild order

1. Bootstrap and deploy the stacks: `ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml -K` (Pulse), then `ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K -e truenas_start=arr` (and `plex`, `jellyfin`, `maintainerr`).
2. Set the qBittorrent password with `scripts/set-qbittorrent-password.py`.
3. Wire the apps: `ansible-playbook -i ansible/inventory/truenas.yml ansible/truenas.yml -K -e wire_apps=true`.
4. Add `-e vpn_enabled=true` to steps 1 and 3 if the stack runs with Gluetun. Steps 1 and 3 use the TrueNAS playbook for the arr stack.
5. Do the manual steps below.

## Gitea (LXC 103)

Gitea runs as a native install (not Docker): the binary `/usr/local/bin/gitea`, a systemd unit `gitea.service` running as the `gitea` user, and config in `/etc/gitea/app.ini`. The database is SQLite at `/var/lib/gitea/data/gitea.db`.

**Repositories** are on the 50G volume mounted at `/gitea` (`/gitea/repositories`). The nightly backup covers that volume. Keep the database on the container's own disk. SQLite doesn't work reliably on network shares, which is why the repos are not on the Samba share.

The `gitea` role (`ansible/roles/gitea`) manages it, and creates only what's missing: the pinned binary (checked against the upstream SHA-256), the user, the folders, `app.ini`, and the unit. On the live host it changes nothing. The secrets (`GITEA_INTERNAL_TOKEN`, `GITEA_JWT_SECRET`, `GITEA_LFS_JWT_SECRET`) come from `ansible/secrets/apps.env.sops`.

**First admin (fresh installs):** if `GITEA_ADMIN_USERNAME`, `GITEA_ADMIN_PASSWORD`, and `GITEA_ADMIN_EMAIL` are in sops, the role creates that admin when the database has no users. Without them, create the admin by hand: `sudo -u gitea /usr/local/bin/gitea admin user create --admin --username <name> --email <email> --config /etc/gitea/app.ini`.

**Setup on a new container:** bootstrap it first (`lxc-bootstrap.yml`, see [Proxmox](infra.md#fresh-host)), then run `site.yml --limit gitea -K`.

## Network LXC (101)

Nginx Proxy Manager and Tailscale run here from `network/compose.yml`, deployed by the `network` role to `/docker/network`. The role installs Docker from Docker's Debian repository if it's missing, so a fresh container needs nothing by hand. Its data is in `/docker/network/data` and `/docker/network/letsencrypt`, and it's never overwritten by the role. Tailscale's state is in `/docker/network/tailscale`.

The LXC was created before Tofu's bootstrap, and root can't log in over SSH. So the admin user is created by hand once, from the PVE shell (`ssh root@<pve-ip>`):

```bash
pct exec 101 -- bash -c 'apt-get update -qq && apt-get install -y -qq sudo python3 ca-certificates && (id -u emrecan >/dev/null 2>&1 || useradd -m -u 1000 -U -s /bin/bash emrecan) && usermod -aG sudo,docker emrecan'
cat ~/.ssh/id_ed25519.pub | ssh root@<pve-ip> 'pct exec 101 -- bash -c "install -d -m 700 -o 1000 -g 1000 /home/emrecan/.ssh && cat >> /home/emrecan/.ssh/authorized_keys && chown 1000:1000 /home/emrecan/.ssh/authorized_keys && chmod 600 /home/emrecan/.ssh/authorized_keys"'
pct exec 101 -- passwd emrecan   # type the admin password (from sops), not the chat
```

Then check: `ssh emrecan@<network-ip> id`.

**Gitea (103, `<gitea-ip>`)** was set up the same way, with `103` in place of `101` and the address above. Its user has sudo but no `docker` group, because gitea doesn't run Docker. Check with `ssh emrecan@<gitea-ip> 'id && sudo -v && echo sudo-ok'`.

### Tailscale (subnet router)

Tailscale runs in a container from `network/compose.yml`, with host networking. It advertises `192.168.1.0/24`, so tailnet devices reach the LAN: pve, the other LXCs, and NPM by name. The role sets IP forwarding in `/etc/sysctl.d/99-tailscale.conf`. Tailscale is only in the container, not on the LXC host. A host install would hold the tun device and block the container. The auth key is never in the repo: sign in by hand.

Order for the first deploy:

1. **pve host, once (manual):** give the LXC the tun device. Add these lines to `/etc/pve/lxc/101.conf`, then restart 101 (`pct stop 101 && pct start 101`):

   ```
   lxc.cgroup2.devices.allow: c 10:200 rwm
   lxc.mount.entry: /dev/net/tun dev/net/tun none bind,create=file
   ```

   Check with `pct exec 101 -- ls -l /dev/net/tun`. Tofu doesn't manage these lines. `tofu -chdir=infra plan -var-file=envs/pve.tfvars` should still show no changes for 101.
2. **Deploy (Ansible):** `ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml --limit network -K`. This creates `/docker/network/tailscale`, sets IP forwarding and starts the stack.
3. **Sign in (manual):** `ssh root@<pve-ip> 'pct exec 101 -- docker logs tailscale 2>&1 | tail -20'`. Open the login URL and approve the `network` machine.
4. **Approve the route (manual):** in the Tailscale admin console, open `network`, choose Edit route settings, and enable `192.168.1.0/24`.
5. **Clients (manual):** on each device that should reach the LAN, turn on the subnet routes setting (Android and iOS: "Use subnet routes"; Linux: `tailscale up --accept-routes`). Phones and laptops outside the house need this.

Check from a device on the tailnet: `ping 192.168.1.114` (pve), `http://<network-ip>:81` (NPM), and `https://pulse.emrecanaltinsoy.com`.

**Gotchas:**
- This LXC doesn't allow `SYS_MODULE`, so the compose file only adds `NET_ADMIN`.
- A global nameserver in the Tailscale admin console (DNS) applies to every device. If it doesn't answer, all name lookups fail on the clients. Keep it only if it's running.

## Rotating the Cloudflare token (NPM certificates)

NPM uses one Cloudflare API token to prove domain ownership for the wildcard certificate (DNS challenge). The token is stored in `ansible/secrets/apps.env.sops` as `CLOUDFLARE_API_TOKEN`. The network role writes it to `/docker/network/letsencrypt/credentials/credentials-1` on every run, so the sops value is the source of truth.

1. In Cloudflare, create a new token: **My Profile → API Tokens → Create Token**, with `Zone → DNS → Edit` and `Zone → Zone → Read`, limited to the domain.
2. Put it in sops. The editor opens, so set `CLOUDFLARE_API_TOKEN` to the new value and save:
   ```bash
   export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
   sops --input-type dotenv --output-type dotenv ansible/secrets/apps.env.sops
   ```
3. Apply it to the network LXC (in a terminal, it asks for the sudo password):
   ```bash
   ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml --limit network -K
   ```
4. Test a renewal without issuing a certificate: `ssh emrecan@<network-ip> 'sudo docker exec nginx-proxy-manager certbot renew --dry-run --cert-name npm-1'`. It can take a few minutes, because certbot waits a random delay and then for DNS to propagate. It should end with `Congratulations, all simulated renewals succeeded`.
5. Revoke the old token in Cloudflare.

Never paste the token into chats or logs. NPM's debug log can print the credentials it reads, so keep the logs private.

## Homepage (LXC 107)

Dashboard for the homelab: every machine (with its VM or container ID and address) and every web UI. It runs the official Homepage Docker image in an unprivileged Debian 12 LXC. Tofu creates the container (`infra/homepage.tf`, `nesting` on for Docker; PVE assigns the MAC, see the `guests` output), and `ansible/homepage.yml` installs Docker and starts the stack from `/opt/homepage/compose.yml`.

- **Address:** `<homepage-ip>`, whatever DHCP gave the container. Reserve it on the router for the MAC in the `guests` output so it stays the same. It comes from `homepage_ip` in `infra/envs/<node>.tfvars`; after changing it, run `tofu apply` and then `scripts/gen-inventory.py`.
- **Version:** Homepage runs `ghcr.io/gethomepage/homepage:latest`, like the other stacks. `ansible/update.yml` pulls new versions (see [Deploy](deploy.md#updating)).
- **Host names:** Homepage rejects any Host header it doesn't know, so it answers "Host validation failed" through the proxy. Add the name you open it at to `homepage_extra_allowed_hosts` in `ansible/roles/homepage/vars/main.yml` (currently `homepage.emrecanaltinsoy.com`), then run `ansible/homepage.yml`.
- **Config:** `services.yaml`, `settings.yaml`, and `widgets.yaml` under `/opt/homepage/config`, written by Ansible on every run. Edit the lists in `roles/homepage/vars/main.yml`, not the files on the host.
- **Machines:** the list is in `homepage_machines` (Proxmox node, pulse 106, TrueNAS, network 101, gitea 103, homeassistant 105, homepage 107). Addresses come from `ansible/inventory/pve.yml` and `ansible/inventory/truenas.yml`. Each machine shows a ping status. The Proxmox node also shows the cluster widget (VM and container counts, node CPU and memory).
- **Services:** web UIs on TrueNAS (media and arr apps), pulse (Pulse), network, gitea, and Home Assistant. Each entry's status badge comes from `siteMonitor`, which must be a full URL. Plex is checked at `/identity` and the arr apps at `/ping`, because their front pages need a login and would show as errors. Tautulli is left out because it stays off (see [Deploy](deploy.md#tautulli)).
- **Troubleshooting:** a red ERROR badge means the check failed, not necessarily that the service is down. Test the check from the Homepage container with `docker exec homepage node -e` and `fetch('http://localhost:3000/api/siteMonitor?groupName=<group>&serviceName=<name>')`. Set `LOG_LEVEL: debug` in the compose file to see the reason in the logs.
- **Access:** `http://<homepage-ip>:3000`. The allowed hosts are set in the compose file, so the address you use must be in that list.
- **Docker socket:** not mounted. The dashboard doesn't use Docker widgets. Adding the socket would give the container root-level access to the host.
- **Widgets:** live stats from the apps, set in `homepage_services` (`widget:` entries in `roles/homepage/vars/main.yml`):
  - qBittorrent, Prowlarr, Sonarr, Radarr, Lidarr, Bazarr. The arr and Bazarr keys are read from the live app configs on TrueNAS at deploy time, so they always match the apps. Nothing is stored in git.
  - Proxmox node (cluster widget). It uses the read-only token `homepage@pve!dashboard` (`PVEAuditor` role on `/`). Its ID and secret are in `ansible/secrets/apps.env.sops` as `HOMEPAGE_PVE_TOKEN_ID` and `HOMEPAGE_PVE_TOKEN_SECRET`. To rotate it: create a new token with `pveum user token add homepage@pve <name> --privsep 1`, grant `PVEAuditor` to it, put the new secret in sops, and re-run the playbook.
  - The secrets go to `/opt/homepage/.env` (mode 0600), which the compose file loads. Homepage reads them through `{{HOMEPAGE_VAR_*}}` placeholders in the config.
  - Not yet: Jellyfin and Seerr. Add a key to `apps.env.sops` (`JELLYFIN_API_KEY` from Dashboard, API Keys; `SEERR_API_KEY` from Settings, General), then a `widget:` entry with `type: jellyfin` or `seerr` and the matching `HOMEPAGE_VAR_*` line in `templates/env.j2`.
- **Backups:** not in the nightly job. The config is in git, and the container can be rebuilt with the scripts.

## Pulse (LXC 106)

Monitoring for the Proxmox node. It runs `rcourtman/pulse` in Docker, in an unprivileged Debian 12 LXC (`infra/pulse.tf`, `nesting` on for Docker). Its address is `pulse_ip` in `infra/envs/<node>.tfvars`. The NPM entry for `pulse.emrecanaltinsoy.com` and the Homepage link point at it.

- **Stack:** `/docker/homelab/pulse` (compose file from `pulse/compose.yml`, written by `ansible/roles/pulse`). Port 7655.
- **Data:** `/docker/homelab/pulse/pulse-data`. It holds Pulse's encryption key and its config. Ansible never touches the contents. Keep a copy off the host, as with the other backups (see [Backup and recovery](backup-recovery.md)).
- **Update:** `ansible/update.yml` (or `scripts/update.sh pulse`).

## Homarr (LXC 108)

A test dashboard, to compare with Homepage before deciding whether Homepage goes. Unprivileged Debian 12 LXC (`infra/homarr.tf`), stack in `/opt/homarr`, port 7575 (`ansible/roles/homarr`).

- **Setup:** `ansible-playbook -i ansible/inventory/pve.yml ansible/homarr.yml -K`. Standalone, not in `site.yml`.
- **Secret key:** `/opt/homarr/.env` holds `SECRET_ENCRYPTION_KEY`. It's generated once and never replaced, or the stored secrets stop decrypting. The config lives in `/opt/homarr/appdata`.
- **Version:** `ghcr.io/homarr-labs/homarr:latest`. Check the image name on the Homarr docs if the pull fails.

## Tested versions

Images use `latest`, so a fresh pull can move. These are the versions we've seen and tested:

| App | Image | Last seen running | Notes |
|-----|-------|-------------------|-------|
| Jellyfin | `lscr.io/linuxserver/jellyfin:latest` | 12.4.0 | The first-run wizard and sign-in work with the `Authorization` header. Newer versions reject `X-Emby-Authorization` |
| Seerr | `ghcr.io/seerr-team/seerr:latest` | 3.5.1 | |

When `latest` moves, check the apps after the update (sign-in, libraries, requests). Pinning a version is an option if a new release breaks the first-run setup.

## Manual steps

These can't be automated yet, or need a person to sign in.

- **Plex:** sign in and claim the server through plex.tv. Libraries point at `/data/movies`, `/data/shows`, and `/data/music`.
- **Jellyfin and Seerr on a fresh install:** `media_first_run` runs the Jellyfin startup wizard, creates the admin and the Movies, Shows, and Music libraries, then sets Seerr up with the same admin. Run it with `-e first_run=true` on the TrueNAS playbook, after Jellyfin and Seerr are up. It only does something when Jellyfin's wizard isn't complete and Seerr isn't initialized. On a live host it does nothing. See [Deploy](deploy.md#roles).
- **Backups:** copy the archives off the host with `scripts/pull-backups.sh` (see [Backup and recovery](backup-recovery.md#copy-archives-off-the-host)).
- **Network LXC (101):** the raw USB serial lines in its config were unused (NPM doesn't need them, and the devices aren't on the host).
- **Home Assistant (VM 105), SSH add-on:** install *Advanced SSH & Web Terminal* in the HA UI, set `ssh.authorized_keys` to your public key, `ssh.username` to `root`, and start it (see [Home Assistant from scratch](infra.md#home-assistant-from-scratch)). The API can't do this reliably.
- **Home Assistant (VM 105), USB stick:** add `usb0: host=10c4:ea60` as `root@pam` in the Proxmox UI (Hardware, Add, USB Device). The token can't set it, and Tofu ignores `usb` (see `infra/homeassistant.tf`). The ID is a Silicon Labs CP210x USB-serial adapter.
- **After a Pulse rebuild:** the SSH host key changes. Run `ssh-keygen -R <pulse-ip>` on this machine.
