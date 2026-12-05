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

On a fresh install, the `arr_keys` role writes each app's `config.xml` (and Bazarr's `config.yaml`) with its key from sops, before the app starts. Existing configs are not touched. The keys can be rotated by editing `arr.env.sops`, but only fresh installs pick them up. For a live app, change the key in its UI (Settings → General → Security) and update the sops value to match.

## API wiring (`arr_wiring`)

The wiring connects the apps through their APIs. It's off by default, so the live servarr isn't changed. Run it on a rebuild with:

```bash
ansible-playbook -i ansible/inventory.yml ansible/site.yml -e wire_apps=true
```

It adds:

- **Root folders:** `/data/shows` (Sonarr), `/data/movies` (Radarr), `/data/music` (Lidarr).
- **Download clients:** qBittorrent in Sonarr, Radarr, Lidarr, and Prowlarr. NZBGet has been removed (qBittorrent is the only download client).
- **Prowlarr links:** Sonarr, Radarr, and Lidarr as applications, with full sync.

Each step checks first and only adds what's missing. API keys are read from each app's `config.xml` on the host, so the wiring works on live and rebuilt installs.

Host names: the containers reach each other by container name (`qbittorrent`, `prowlarr`, `sonarr`, and so on) on `servarrnetwork`. With `-e vpn_enabled=true`, qBittorrent and Prowlarr run inside Gluetun, so their host name is `gluetun`.

## Changing the qBittorrent password

```bash
scripts/set-qbittorrent-password.py
```

The script asks for the new password twice. Then it:

1. Logs in to qBittorrent with the current password from sops. On a fresh install, it uses the temporary password from qBittorrent's logs.
2. Sets the new password in qBittorrent.
3. Updates the qBittorrent client in Sonarr, Radarr, Lidarr, and Prowlarr.
4. Re-encrypts the new value into `apps.env.sops`.

It stops before changing anything if the login fails. Run it on a rebuild before the wiring, because Sonarr and Radarr test the client when it's added.


## Rebuild order

1. Bootstrap and deploy the stacks: `ansible-playbook -i ansible/inventory.yml ansible/site.yml -K`.
2. Set the qBittorrent password with `scripts/set-qbittorrent-password.py`.
3. Wire the apps: `ansible-playbook -i ansible/inventory.yml ansible/site.yml -e wire_apps=true`.
4. Add `-e vpn_enabled=true` to steps 1 and 3 if the stack runs with Gluetun.
5. Do the manual steps below.

## Network LXC (101)

Nginx Proxy Manager runs here from `network/compose.yml`, deployed by the `network` role to `/docker/network`. Its data is in `/docker/network/data` and `/docker/network/letsencrypt`, and it's never overwritten by the role. Portainer is in the same compose file behind the `portainer` profile, so it's off by default.

The LXC was created before Tofu's bootstrap, and root can't log in over SSH. So the admin user is created by hand once, from the PVE shell (`ssh root@192.168.1.114`):

```bash
pct exec 101 -- bash -c 'apt-get update -qq && apt-get install -y -qq sudo python3 ca-certificates && (id -u emrecan >/dev/null 2>&1 || useradd -m -u 1000 -U -s /bin/bash emrecan) && usermod -aG sudo,docker emrecan'
cat ~/.ssh/id_ed25519.pub | ssh root@192.168.1.114 'pct exec 101 -- bash -c "install -d -m 700 -o 1000 -g 1000 /home/emrecan/.ssh && cat >> /home/emrecan/.ssh/authorized_keys && chown 1000:1000 /home/emrecan/.ssh/authorized_keys && chmod 600 /home/emrecan/.ssh/authorized_keys"'
pct exec 101 -- passwd emrecan   # type the admin password (from sops), not the chat
```

Then check: `ssh emrecan@192.168.1.116 id`.

**Cut-over from the old setup** (the NPM container is `proxy-nginx-proxy-manager-1`, managed from Portainer at `/data/compose/1`). Expect a short outage on ports 80, 81, and 443:

```bash
# 1. Stop the old stack so the database isn't copied while it's writing.
ssh root@192.168.1.114 'pct exec 101 -- docker stop proxy-nginx-proxy-manager-1 portainer'
# 2. Copy the data, keeping the originals in /data/compose/1 as a backup.
ssh root@192.168.1.114 'pct exec 101 -- bash -c "mkdir -p /docker/network && cp -a /data/compose/1/data /data/compose/1/letsencrypt /docker/network/"'
# 3. Deploy from the repo (in a real terminal, -K for sudo).
ansible-playbook -i ansible/inventory.yml ansible/site.yml --limit network -K
```

Check the admin UI at `http://192.168.1.116:81`, that the proxy hosts and certificates are there, and that a public site still answers.

**Rollback** (if the new stack misbehaves):

```bash
ssh root@192.168.1.114 'pct exec 101 -- bash -c "cd /docker/network && docker compose down && docker start proxy-nginx-proxy-manager-1"'
```

**After it works:** remove the old containers with `docker rm portainer proxy-nginx-proxy-manager-1` (the `portainer_data` volume stays). Keep `/data/compose/1` for a while as a backup.

## Rotating the Cloudflare token (NPM certificates)

NPM uses one Cloudflare API token to prove domain ownership for the wildcard certificate (DNS challenge). The token lives in `/docker/network/letsencrypt/credentials/credentials-1` on the network LXC. NPM writes this file once and doesn't update it from the UI, so edit the file.

1. In Cloudflare, create a new token: **My Profile → API Tokens → Create Token**, with `Zone → DNS → Edit` and `Zone → Zone → Read`, limited to the domain.
2. In a terminal on your workstation, paste the token at the prompt. Nothing shows while you type:
   ```bash
   printf "New token: "; read -rs T; echo; ssh root@192.168.1.114 "pct exec 101 -- bash -c 'f=/docker/network/letsencrypt/credentials/credentials-1; sed -i "s|^dns_cloudflare_api_token=.*|dns_cloudflare_api_token=\$1|" \$f && chmod 600 \$f'" _ "$T"; unset T
   ```
3. Confirm it changed (prints `1`, never the token): `ssh root@192.168.1.114 'pct exec 101 -- grep -c dns_cloudflare_api_token /docker/network/letsencrypt/credentials/credentials-1'`
4. Test a renewal without issuing a certificate: `ssh emrecan@192.168.1.116 'sudo docker exec nginx-proxy-manager certbot renew --dry-run --cert-name npm-1'`. It can take a few minutes, because certbot waits a random delay and then for DNS to propagate. It should end with `Congratulations, all simulated renewals succeeded`.
5. Revoke the old token in Cloudflare.

Never paste the token into chats or logs. NPM's debug log can print the credentials it reads, so keep the logs private.

## Tested versions

Images use `latest`, so a fresh pull can move. These are the versions we've seen and tested:

| App | Image | Live (servarr 104) | Rebuild test (Dec 5) |
|-----|-------|--------------------|----------------------|
| Jellyfin | `lscr.io/linuxserver/jellyfin:latest` | 10.10.7 | 12.4.0. The first-run wizard and sign-in work with the `Authorization` header. Newer versions reject `X-Emby-Authorization` |
| Seerr | `ghcr.io/seerr-team/seerr:latest` | 3.5.1 | not recorded |

When `latest` moves, rerun the rebuild test (see [New host](new-host.md#rebuild-test)) before relying on the new version. Pinning a version is an option if a new release breaks the first-run setup.

## Manual steps

These can't be automated yet, or need a person to sign in.

- **iGPU passthrough** (Plex and Jellyfin hardware transcoding): add `hostpci0 = 0000:00:02` to VM 104 as `root@pam` in the Proxmox UI. The API token can't set it. Then restart the VM.
- **Plex:** sign in and claim the server through plex.tv. Libraries point at `/data/movies`, `/data/shows`, and `/data/music`.
- **Hermes:** Copilot login: `docker exec -it hermes hermes model`, then the device-code prompt. See [Deploy](deploy.md#hermes-auth).
- **Jellyfin and Seerr on a fresh install:** nothing to do. `media_first_run` runs the Jellyfin startup wizard, creates the admin and the Movies, Shows, and Music libraries, then sets Seerr up with the same admin. It only runs when Jellyfin's wizard isn't complete and Seerr isn't initialized. On a live host it does nothing. See [Deploy](deploy.md#roles).
- **Backups:** copy the archives off the host with `scripts/pull-backups.sh` (see [Backup and recovery](backup-recovery.md#copy-archives-off-the-host)).
- **Network LXC (101), USB serial devices:** Tofu doesn't manage these raw lines, so a rebuilt container needs them added by hand. Edit `/etc/pve/lxc/101.conf` on the PVE host (root) and add:

  ```
  lxc.cgroup2.devices.allow: a
  lxc.cap.drop:
  lxc.cgroup2.devices.allow: c 188:* rwm
  lxc.cgroup2.devices.allow: c 189:* rwm
  lxc.mount.entry: /dev/serial/by-id  dev/serial/by-id  none bind,optional,create=dir
  lxc.mount.entry: /dev/ttyUSB0       dev/ttyUSB0       none bind,optional,create=file
  lxc.mount.entry: /dev/ttyUSB1       dev/ttyUSB1       none bind,optional,create=file
  lxc.mount.entry: /dev/ttyACM0       dev/ttyACM0       none bind,optional,create=file
  lxc.mount.entry: /dev/ttyACM1       dev/ttyACM1       none bind,optional,create=file
  ```

- **Home Assistant (VM 105), USB stick:** add `usb0: host=10c4:ea60` as `root@pam` in the Proxmox UI (Hardware, Add, USB Device). The token can't set it, and Tofu ignores `usb` (see `infra/guests.tf`). The ID is a Silicon Labs CP210x USB-serial adapter.
- **After a kernel upgrade:** reinstall `linux-modules-extra-$(uname -r)` on servarr and the media LXC (see [New host](new-host.md#rebuild-test)). The CIFS mount needs it.
- **After a servarr rebuild:** the SSH host key changes. Run `ssh-keygen -R 192.168.1.130` on this machine.
