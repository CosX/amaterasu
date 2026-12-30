# Backups

Two backups, both on the `rpi-backup` disk in the Proxmox box (a single 2 TB disk, separate
from the `tank` pool that holds the live data).

| | Covers | Schedule | Keeps |
|---|---|---|---|
| restic (`modules/backup.nix`) | Immich originals, Syncthing, the old SMB folders, service state, the RomM library, database dumps, saves from the [arcade table](arcade.md) | nightly, 03:00 | 7 daily, 4 weekly, 6 monthly |
| Proxmox `vzdump`, job `amaterasu-weekly` | the whole VM disk, without NFS data | Sunday 05:30 | 2 |

Not covered: movies and TV, downloads, the old Time Machine and Longhorn backups on
`tank`, and anything offsite. Both backups are in the same machine as the live data.

SQLite files and the UniFi MongoDB are dumped to `/var/backup/state` before each run. The live
database files are excluded, because a copy taken while they are in use can be corrupt. The Immich
and RomM databases come from the nightly dumps in `/var/backup/postgresql`.

## Keys

The repository password is `restic-password` in `secrets/restic.yaml`. Keep it and the age key
somewhere outside this machine. Without the password the backup cannot be read.

## Check and run

On the host, `restic-nas` is restic with the repository and password already set:

```bash
restic-nas snapshots
systemctl start restic-backups-nas
journalctl -u restic-backups-nas
```

## Alerts

`modules/alerts.nix` sends an alert to the `homelab` topic on `ntfy.solgard.solutions` when a
run fails or when there has been no successful run in 36 hours. The Proxmox job
reports its own failures to the same topic, set up by `scripts/proxmox/setup.sh`.

## Restore

Restore to an empty directory first, then copy into place:

```bash
restic-nas restore latest --target /var/tmp/restore --include /var/lib/sonarr
```

For a service with SQLite, stop it, copy its state back, then copy the dump from
`/var/backup/state/<original path>` to the original path. Delete any `-wal` and `-shm` files
next to it and set the owner to match the other files before starting the service.

UniFi, with the `podman-unifi` service stopped:

```bash
podman exec -i unifi-mongo sh -c 'mongorestore --archive --drop --authenticationDatabase admin \
  -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD"' < unifi-mongo.archive
```

## Proxmox side

Not managed by this repo:

- ZFS datasets `rpi-backup/restic` and `rpi-backup/vzdump`
- `/etc/exports`: `/rpi-backup/restic 192.168.1.10(rw,sync,no_subtree_check,no_root_squash,mountpoint)`
  and `/tank/smb 192.168.1.10(ro,sync,no_subtree_check,no_root_squash,mountpoint=/tank)`
- Storage `vzdump-rpi` and the backup job `amaterasu-weekly`
