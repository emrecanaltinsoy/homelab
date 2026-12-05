# Proxmox (OpenTofu)

Back to [README](../README.md). Previous: [Deploy](deploy.md). Next: [Backup and recovery](backup-recovery.md).

`infra/` manages Proxmox guests with OpenTofu and the `bpg/proxmox` provider. It manages:

- `servarr` (VM 104), imported from the existing VM. It can also be created from the cloud image if it's missing (see below).
- `media` (LXC 100), imported from the existing container. It can also be created from the Debian 12 template if it's missing (see below).
- `network` (LXC 101), `gitea` (LXC 103), and `homeassistant` (VM 105), imported as-is. Raw LXC config and USB passthrough aren't managed (see `infra/guests.tf`).
- The `vault-backups` and `local` storage definitions.
- The nightly backup job (see [Backup and recovery](backup-recovery.md)).

Host-specific values (node name, storages, VM IDs, MAC addresses) are in `infra/variables.tf`. See [New host](new-host.md).

## Running it

The API token is in `infra/.env.sops`. Load it into the shell, then run the usual commands:

```bash
export SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
set -a; source <(sops --decrypt --input-type dotenv --output-type dotenv infra/.env.sops); set +a
tofu -chdir=infra plan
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

State is local in `infra/terraform.tfstate` and is gitignored. It's the only record of what's managed, so back it up after every apply with `scripts/backup-tofu-state.sh` (copies to `~/Backups/homelab-tofu`, outside the repo).

Guard rails: `servarr` and `media` have `prevent_destroy = true`. Removing that flag is a deliberate step for a rebuild.

## Proxmox host prerequisites

Tofu creates storage definitions and guests, but it can't create the ZFS datasets and volumes they point to. On a fresh `pve` host, create these first, on the PVE shell:

```bash
zfs create vault/backups                       # backup target for vault-backups (infra/storage.tf)
pvesm alloc vault 100 subvol-100-disk-0 700G --format subvol   # /data in LXC 100
pvesm alloc vault 103 subvol-103-disk-0 50G --format subvol    # /gitea in LXC 103
```

Check the names with `pvesm list vault`. The media LXC section below has the same `/data` command. The volumes hold data, so on the live host they already exist and these must not be run there.

## Creating servarr from scratch

If VM 104 is missing, `tofu apply` creates it from the cloud image, with the same spec as before (4 vCPU, 8 GB RAM, 50 GB disk), and cloud-init for the admin user and SSH key. Settings that matter only for creation (`import_from`, `initialization`) are ignored after import, so the live VM plans clean. This path is planned but not yet tested end to end; see the rebuild test in [Backup and recovery](backup-recovery.md#rebuild-from-scratch-no-backup).

Passthrough isn't in the config, so creation doesn't need `root@pam`. Add it by hand afterwards (see [Apps](apps.md#manual-steps)).

## Creating the media LXC from scratch

If container 100 is missing, `tofu apply` creates it from the Debian 12 template (`infra/media-template.tf`, cached on `local`), with a 32G root disk on `local-lvm`, 2G RAM, and root's SSH key and password from `infra/media.tf`. The `/data` mount uses the existing `vault:subvol-100-disk-0` volume name, so on a fresh host it must exist first. Create it on the host shell before the apply:

```bash
pvesm alloc vault 100 subvol-100-disk-0 700G --format subvol
```

Check the name with `pvesm list vault` on the live host. This path has not been tested end to end.

Then run the one-time bootstrap, which creates the admin user, and the normal playbook:

```bash
ansible-playbook -i ansible/inventory.yml ansible/media-bootstrap.yml -e ansible_user=root
ansible-playbook -i ansible/inventory.yml ansible/site.yml -K
```

`media-bootstrap.yml` connects as root, because the inventory's `ansible_user` overrides it otherwise. It creates `emrecan` (UID/GID 1000, sudo, SSH key) with the admin password from `infra/.env.sops`. It only sets the password when the user is created, so it never changes an existing user.

## Test VM

`infra/test-vm.tf` defines the Ubuntu cloud image used for servarr, and `infra/media-template.tf` the Debian 12 template used for the media LXC. Both are kept on `local`. The test VM from the create-path check (VM 210) was destroyed.
