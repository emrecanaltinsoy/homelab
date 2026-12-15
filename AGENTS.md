# Homelab agent notes

Project context for coding sessions in this repo. Read it first. The global rules in `~/.pi/agent/AGENTS.md` still apply (uv/ruff for Python, npm/biome for JS, no new docs unless asked, no commits unless asked, confirm before rm, pushes, package installs and anything under `~/.ssh` or `.env`).

## What this repo is

Infrastructure as code for the owner's homelab on one Proxmox node (`pve`, <pve-ip>):
- **OpenTofu** (`infra/`) manages Proxmox guests, storages and the nightly backup job.
- **Ansible** (`ansible/`) configures the guests and deploys Docker stacks.
- **sops + age** (`*.sops`) keeps secrets encrypted. The age key is in `~/.config/sops/age/keys.txt`, never in git.
- `docs/` is the committed documentation. `plans/` is local and gitignored.

## Current layout (as of Dec 2026)

| Host | What it runs | Address |
|------|--------------|---------|
| pve (Proxmox 8.4) | hypervisor, ZFS `vault` pool, backups | <pve-ip> |
| pulse (LXC 106) | Pulse only | <pulse-ip> |
| homarr (LXC 108) | Homarr, a test dashboard next to Homepage | <homarr-ip> |
| TrueNAS 25.10.8 (own hardware, not a VM) | arr stack, Plex, Jellyfin, Seerr, Maintainerr, Tailscale, with `/data` on the `media/data` dataset | <truenas-ip> |
| network (LXC 101) | Nginx Proxy Manager, Tailscale (subnet router) | <network-ip> |
| gitea (LXC 103) | Gitea, native install | <gitea-ip> |
| homepage (LXC 107) | Homepage dashboard | <homepage-ip> |
| homeassistant (VM 105) | Home Assistant OS | <homeassistant-ip> |

- The media LXC (100) and its `/data` share were removed. The media is on TrueNAS.
- TrueNAS datasets: `media/data` (the media, NFS export mapped to UID/GID 568) and `apps` (stack folders under `/mnt/apps/homelab`).
- The Ansible inventories are `ansible/inventory/pve.yml` (generated from Tofu, gitignored) and `ansible/inventory/truenas.yml` (hand-written, gitignored).

## Decisions and why

- **Containers run on TrueNAS directly, with Docker Compose.** No VM in between. The alternative (a VM on TrueNAS) was discussed and rejected for now, because iGPU passthrough would take the GPU away from the host.
- **Containers run as UID/GID 568** (the TrueNAS `apps` user), not 1000. The NFS export maps all writes to 568.
- **`/data` is mounted from `${DATA_DIR:-/data}`.** On TrueNAS, `DATA_DIR=/mnt/media/data`. Nothing else sets it, so it keeps the default.
- **Ansible only creates what should exist.** Removals are done by hand. Don't add tasks that delete things, and don't re-add deleted roles or plays.
- **Maintainerr deletion rules stay on "Do nothing" until checked.** It runs on a schedule.
- **Snapshots, not backups, for the media** (weekly, `media/data` and `apps`). A second copy is open, but not planned now.
- **The owner's preferences:** short replies, step-by-step commands to run by hand, one check per step, and nothing run on pve or the hosts without being asked. Ask before destructive steps.

## Working with the owner

- The owner runs commands on pve and TrueNAS, and pastes the output back. Give commands, don't assume they've run.
- `sudo` on TrueNAS and the LXCs needs the password, and Ansible needs `-K`. Check-mode runs (`--check --diff`) are the default way to test Ansible changes.
- Syntax checks (`ansible-playbook --syntax-check`, `bash -n`, `python3 -m py_compile`, `tofu validate`) don't touch hosts, and are fine to run without asking.
- Don't run `ansible-playbook` (even with `--check`) or anything on pve without the owner's go-ahead.
- Screenshots arrive as `/tmp/pi-clipboard-*.png`. Read them with the `read` tool.

## Gotchas already hit

- **Loading secrets for Tofu:** use `set -a; source <(sops --decrypt --input-type dotenv --output-type dotenv infra/.env.sops); set +a`. `sops exec-env` doesn't work on `.env.sops` files.
- **Editing a `.env.sops`:** decrypt to the gitignored plaintext `.env`, edit, encrypt back with `--filename-override`, then delete the plaintext.
- **Folded YAML with Jinja `'\n'` joins** produced one line with literal `\n`. Use a template file (`templates/*.j2`) for multi-line files.
- **Ansible skips `shell` tasks in check mode** unless `check_mode: false` is set.
- **`tar` extraction overwrites folder modes** with the source values. Ansible then fixes them on the next run.
- **Seerr's image runs as its own user** and can't write a folder owned by 568. Its compose service has `user: "${PUID}:${PGID}"`.
- **Plex and Jellyfin need `group_add`** for the GPU groups on TrueNAS: `video` (44) and `render` (107). Check them with `ls -ln /dev/dri`.
- **Removing an LXC with Tofu:** remove its state entry (`tofu state rm`) before any apply. Otherwise Tofu plans to destroy it, since the `prevent_destroy` guard goes away with the module.
- **Tofu's nightly backup job:** the zstd compression isn't exposed by the provider. Check it with `pvesh get /cluster/backup/<id>` after an apply.
- **Jellyfin's Published Server URI** in the UI overrides the env var. The env var is set, but the UI field is empty, so it isn't used.
- **Heredocs in the owner's zsh** can hang if the closing `EOF` is missing. Prefer one-line `python3 -c` commands in instructions.
- **Tailscale on LXC 101:** the tun device isn't passed by Tofu. It's added by hand in `/etc/pve/lxc/101.conf` (see `docs/apps.md`). The container can't use `SYS_MODULE`, and a Tailscale install on the LXC host blocks it (`tailscale0 busy`).
- **Tailscale global DNS:** a nameserver set in the admin console applies to every device. A dead one breaks all name lookups on the clients.

## Where things are

- `ansible/roles/truenas_stacks/` prepares the TrueNAS stacks (folders, compose, `.env`). Its vars hold the paths and IDs. Stacks start one at a time with `-e truenas_start=<stack>`.
- `ansible/truenas.yml`: arr seeding, preparation, first run (`-e first_run=true`), wiring (`-e wire_apps=true`).
- `ansible/site.yml`: Pulse on pulse, NPM on network, Gitea on gitea. `ansible/homarr.yml`: Homarr (standalone).
- `ansible/update.yml`: apt on all Linux hosts, Docker stacks on pulse, homarr, TrueNAS, network and homepage.
- `scripts/fresh-host/`: numbered steps for a fresh Proxmox node, plus step 20 for the TrueNAS stacks.
- `docs/truenas.md`: the TrueNAS setup, stack notes and the fresh-install sequence.
- `docs/` otherwise covers Proxmox, Tofu, backups, apps and the new-host steps.
