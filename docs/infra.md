# Proxmox (OpenTofu)

Back to [README](../README.md). Previous: [Deploy](deploy.md). Next: [Backup and recovery](backup-recovery.md).

`infra/` manages Proxmox guests with OpenTofu and the `bpg/proxmox` provider. It manages:

- `servarr` (VM 104), imported from the existing VM. It can also be created from the cloud image if it's missing (see below).
- `media` (LXC 100), imported from the existing container. It can also be created from the Debian 12 template if it's missing (see below).
- `homepage` (LXC 107), the dashboard. Created from the template when missing (see [Apps](apps.md#homepage-lxc-107)).
- `network` (LXC 101), `gitea` (LXC 103), and `homeassistant` (VM 105), imported as-is. The USB passthrough on VM 105 isn't managed (see `infra/homeassistant.tf` and [Apps](apps.md#manual-steps)).
- The `vault-backups` and `local` storage definitions.
- The nightly backup job (see [Backup and recovery](backup-recovery.md)).

Values for the node are in two places:

- `infra/variables.tf` has the node's choices (storages, guest IDs, sizes, images). Defaults match the live node.
- `infra/envs/<node>.tfvars` (gitignored) has the values that differ per node: the Proxmox address, each guest's LAN address, the backup path, and the backup job ID. Copy `infra/envs/example.tfvars` to start. It has no defaults, so Tofu stops if it's missing.

MAC addresses aren't set in code. PVE assigns them on creation, and the `guests` output shows them. Reserve each guest's IP on the router for its MAC. See [New host](new-host.md).

## Running it

The API token is in `infra/.env.sops`. Load it into the shell, then run the usual commands:

```bash
export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
set -a; source <(sops --decrypt --input-type dotenv --output-type dotenv infra/.env.sops); set +a
tofu -chdir=infra plan -var-file=envs/pve.tfvars
```

`sops exec-env` doesn't work with `.env.sops` files, because it parses the file as JSON, so use the `source` form above.

A clean plan (`No changes`) means the config matches the live guests.

## The API token

The token is `tofu@pve!iac`, with privilege separation on. Its own ACL is the `TofuHomelab` role on `/`, and effective permissions are the token's ACL intersected with the user's. The role has only what Tofu uses:

- VMs and containers: `VM.Allocate`, `VM.Audit`, `VM.Clone`, `VM.Config.*` (CDROM, CPU, Cloudinit, Disk, HWType, Memory, Network, Options), `VM.Monitor`, `VM.PowerMgmt`.
- Storage: `Datastore.Allocate`, `Datastore.AllocateSpace`, `Datastore.AllocateTemplate`, `Datastore.Audit`.
- Network: `SDN.Use`, `SDN.Audit`.
- Host: `Sys.Audit`, `Sys.Modify` (backup job and storage definitions).

To create it on a new node, run on the PVE shell:

```bash
pveum user add tofu@pve --comment "OpenTofu IaC"
pveum aclmod / -user tofu@pve -role PVEVMAdmin
pveum aclmod / -user tofu@pve -role PVEDatastoreAdmin
pveum aclmod / -user tofu@pve -role PVESDNUser
pveum role add TofuHomelab -privs "VM.Allocate VM.Audit VM.Clone VM.Config.CDROM VM.Config.CPU VM.Config.Cloudinit VM.Config.Disk VM.Config.HWType VM.Config.Memory VM.Config.Network VM.Config.Options VM.Monitor VM.PowerMgmt Datastore.Allocate Datastore.AllocateSpace Datastore.AllocateTemplate Datastore.Audit SDN.Use SDN.Audit Sys.Audit Sys.Modify"
pveum aclmod / -token "tofu@pve!iac" -role TofuHomelab
pveum user token add tofu@pve iac --privsep 1 --comment "homelab"
```

Add the token's ACL before turning privilege separation on, or the token has no permissions. The user-level roles above are a fallback. The token's own ACL is what limits Tofu.

The last command prints the secret once. Store it in `infra/.env.sops` as `PROXMOX_VE_API_TOKEN=tofu@pve!iac=<secret>` and set `PROXMOX_VE_ENDPOINT`.

To check the token's effective permissions: `pvesh get /access/permissions --userid 'tofu@pve!iac'`. To roll back to the full user permissions: `pveum user token modify tofu@pve iac --privsep 0`.

Only root can set PCI passthrough (`hostpci`), so the token can't manage it. See [Apps](apps.md#manual-steps).

## State

State is local and gitignored. Each node has its own workspace: `default` is the live node (`infra/terraform.tfstate`), and a new node gets its own (`tofu -chdir=infra workspace new <node>`, then `workspace select`). This keeps a new node's plan from reading the live node's records. It's the only record of what's managed, so back it up after every apply with `scripts/backup-tofu-state.sh`. The script saves the current workspace to `~/Backups/homelab-tofu`, outside the repo.

Guard rails: `servarr` and `media` have `prevent_destroy = true`. Removing that flag is a deliberate step for a rebuild.

## LXC module

`infra/modules/lxc` defines one container. Each LXC has its own file in `infra/` (`media.tf`, `network.tf`, `gitea.tf`) with a module call, its own ID, mount points, and network settings. Sizes come from `lxc_sizes` and `vm_sizes` in `infra/variables.tf`, and the MAC is assigned by PVE. VMs (`servarr.tf`, `homeassistant.tf`) are plain resources, since the module is for containers. The module sets the shared guards (`prevent_destroy`, and the attributes that only matter on creation are ignored after import). Network (101) and gitea (103) use it. Media (100) still uses its own resource, and it'll move the same way.

Each module call holds the full creation settings: template, sizes, mounts, and network. Tofu creates a container only when it's missing from state, so an existing one is skipped. A container that's missing from both the host and state is created from the template, without a restore. For gitea's data, `gitea_data_volume` defaults to the existing volume. On a fresh host, set it to `vault` to allocate a new 50G volume.

To move a container to the module, add a `module` block, then a `moved` block from the old resource address to `module.<name>.proxmox_virtual_environment_container.this`, and remove any old import block. `tofu plan` should then show only the move. Apply only when that's the case.

## Proxmox host prerequisites

Tofu creates storage definitions and guests, but it can't create the ZFS dataset behind the backup storage. On a fresh `pve` host, create it first, on the PVE shell:

```bash
zfs create vault/backups   # backup target for vault-backups (infra/storage.tf); step 1 does this from backup_path
```

The `/data` volume for LXC 100 is created by Proxmox on the first apply (see [Creating the media LXC](#creating-the-media-lxc-from-scratch)). Don't run anything here on the live host: its volumes already exist.

## Creating servarr from scratch

If VM 104 is missing, `tofu apply` creates it from the cloud image, with the same spec as before (4 vCPU, 8 GB RAM, 50 GB disk), and cloud-init for the admin user and SSH key. Settings that matter only for creation (`import_from`, `initialization`) are ignored after import, so the live VM plans clean. The create path was tested end to end on a scratch VM (VM 204, see the rebuild test in [New host](new-host.md#rebuild-test)). The full from-scratch rebuild is in [Backup and recovery](backup-recovery.md#rebuild-from-scratch-no-backup).

Passthrough isn't in the config, so creation doesn't need `root@pam`. Add it by hand afterwards (see [Apps](apps.md#manual-steps)).

## Fresh host

Set `fresh_host=true` on a new Proxmox node. Then `tofu apply` creates what's missing: the containers from the template, servarr from the cloud image, the storages, and the nightly backup job. Imports for live-only machines are skipped, and media and gitea get new `vault` volumes.

After that, in order:

1. Run `lxc-bootstrap.yml` for each new container: `-e ansible_user=root --limit <new-host>`.
2. Run `site.yml` for servarr (Pulse) and the media LXC (Samba), and `truenas.yml` for the TrueNAS stacks.
3. Restore the data from backup (media share, gitea, NPM, Home Assistant). The apply doesn't restore data.
4. Do the manual steps in [Apps](apps.md#manual-steps).

Home Assistant (VM 105) is built from the HAOS image on a new host (see [Home Assistant from scratch](#home-assistant-from-scratch)). Its config comes back from a Home Assistant backup once that's set up, and until then it's a fresh install.

## Creating the media LXC from scratch

If container 100 is missing, `tofu apply` creates it from the Debian 12 template (`infra/media-template.tf`, cached on `local`), with a 32G root disk on `local-lvm`, 2G RAM, and root's SSH key and password from `infra/media.tf`. The `/data` mount is `media_volume`. The default is the existing volume `vault:subvol-100-disk-0`, which is right for the live host. On a fresh host, pass a storage ID so Proxmox creates a new 700G subvolume:

```bash
tofu -chdir=infra apply -var-file=envs/<node>.tfvars -var 'fresh_host=true'
```

`fresh_host` also skips the imports for machines that exist only on the live host, and creates new data volumes on `data_pool` for media and gitea. See [Fresh host](#fresh-host).

A storage ID as the volume allocates a new one. This was checked with a scratch container (150) and a 1G volume, which Proxmox created as `vault:subvol-150-disk-0`. The media volume itself is then empty, so the share starts empty. A new volume's top level is owned by root, so the `samba` role sets that top level to the admin user (not recursive, so the live share isn't touched).

Tested on Dec 5 with a second scratch container (150) with `/data` on `vault`: the bootstrap, then the `samba` role as root. `smbd` and `nmbd` start, the config passes `testparm`, `emrecan` signs in over SMB, a wrong password is rejected, and a second run changes nothing. The scratch container and its volume were removed.

Then run the one-time bootstrap, which creates the admin user, and the normal playbook:

```bash
ansible-playbook -i ansible/inventory/pve.yml ansible/lxc-bootstrap.yml -e ansible_user=root
ansible-playbook -i ansible/inventory/pve.yml ansible/site.yml -K
```

`lxc-bootstrap.yml` creates `emrecan` (UID/GID 1000, sudo, SSH key) with the admin password from `infra/.env.sops`. It only sets the password when the user is created, so it never changes an existing user. A fresh container is reached as root (`-e ansible_user=root`, no sudo). An existing container is reached as `emrecan` with sudo, so root SSH can stay closed:

```bash
ansible-playbook -i ansible/inventory/pve.yml ansible/lxc-bootstrap.yml --limit <host> -K
```

## Test VM

`infra/test-vm.tf` defines the Ubuntu cloud image used for servarr, and `infra/media-template.tf` the Debian 12 template used by the media, network, and gitea containers. Both are kept on `local`. The test VM from the create-path check (VM 210) was destroyed.

## Home Assistant from scratch

Home Assistant OS (VM 105) is created from the HAOS image, and the first run is automated. Restoring a Home Assistant backup isn't automated yet (waiting on the NAS).

1. **Image (Ansible, on the PVE host).** `ansible/pve-haos.yml` downloads the release image from GitHub (`haos_version` in `ansible/roles/haos_image/vars/main.yml`), checks its SHA-256 against the GitHub release, and decompresses it to `/var/lib/vz/import/haos_ova-<version>.qcow2`. The provider can't decompress `.xz`, which is why this runs first. It skips the download when the file is there.

   ```bash
   ansible-playbook -i ansible/inventory/pve.yml ansible/pve-haos.yml
   ```

2. **VM (Tofu).** `tofu apply` creates VM 105 from that image if it's missing (`haos_version` in `infra/variables.tf` must match step 1). On a fresh host set `fresh_host=true`. The import of the live VM is then skipped. The VM spec matches the live VM: OVMF, q35, 2 vCPU (`x86-64-v2-AES`), 4 GB RAM, 32 GB disk, `virtio` NIC (PVE assigns the MAC, see `guests` output). USB isn't in the config (see [Apps](apps.md#manual-steps)).

3. **First run (Ansible).** On a new VM, `ansible/homeassistant.yml` creates the owner from `ansible/secrets/homeassistant.env.sops` (`HA_OWNER_USERNAME`, `HA_OWNER_PASSWORD`), then finishes onboarding (core config, analytics, integration). On an existing VM it skips everything. It needs the VM's address:

   ```bash
   ansible-playbook -i ansible/inventory/pve.yml ansible/homeassistant.yml
   ```

   The address comes from `homeassistant_ip` in `infra/envs/<node>.tfvars`, and it must match the router reservation for the MAC in the `guests` output. After changing it, run `tofu apply` and `scripts/gen-inventory.py <node>`. Override it with `-e ansible_host=<address>` if needed.

   The owner login is the one in the sops file. The live VM's owner is not in that file, so don't run this against VM 105 unless the file matches that owner.

4. **SSH add-on (manual).** In the HA UI, install *Advanced SSH & Web Terminal* and set `ssh.authorized_keys` to your public key, `ssh.username` to `root`, and `sftp` to true. Start it. After that, `ssh root@<address>` works with your key. The add-on's install call through the Supervisor API returns an empty error even when it succeeds, so this step is manual.

Tested on a scratch VM (VM 206, created by Tofu with `fresh_host=true` in a Tofu workspace, then destroyed): the image download, the Tofu create, and the onboarding all pass, and a second run changes nothing. The live VM 105 was stopped for the test and started again on Dec 6 with the new CPU type, after the plan was checked. The Tofu plan is clean.

To test from scratch yourself without touching VM 105, use a Tofu workspace (`tofu workspace new ha-test`), pass `-var-file=envs/<node>.tfvars -var homeassistant_vm_id=<scratch ID> -var fresh_host=true`, and `tofu apply -target=proxmox_virtual_environment_vm.homeassistant`. Remove the VM with `tofu state rm` and `qm destroy <ID> --purge`, then delete the workspace.
