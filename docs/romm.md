# RomM

[RomM](https://romm.app) keeps the game library for the [arcade table](arcade.md) at
`romm.solgard.solutions`: upload games in the browser, get covers, and sync saves with the table.
`modules/romm.nix` runs it as a container. Like everything but the blog, it is only reachable at
home and over Tailscale.

| What | Where |
|---|---|
| Games | `/var/lib/romm/library/roms/<system>` |
| BIOS files | `/var/lib/romm/library/bios/<system>` |
| Uploaded saves | `/var/lib/romm/assets` |
| Database | `romm` in the host's PostgreSQL |

Batocera's system folder names (`snes`, `psx`, `megadrive`) work as they are. A game with several
files, such as a `.cue` and a `.bin`, needs its own folder: `psx/Tekken 3/Tekken 3.cue`.

The container runs as the `romm` user and logs in to PostgreSQL over the local socket, so there is
no database password. Restic backs up everything except covers and screenshots.

## First start

1. Open <https://romm.solgard.solutions> and create the admin account right away. Until then
   anyone on the network can.
2. Add games, either by uploading them in the browser or by copying a whole folder:

   ```bash
   rsync -rt --exclude .DS_Store roms/ root@192.168.1.10:/var/lib/romm/library/roms/
   ssh root@192.168.1.10 chown -R romm:romm /var/lib/romm/library
   ```

   Copied files are scanned after about five minutes. Scan in the web UI to do it at once.

Covers and names come from Hasheous and Libretro, which need no account. For ScreenScraper or IGDB,
add their keys to `romm-env` in `secrets/romm.yaml`.

## Batocera v44: Grout

[Grout](https://grout.romm.app) is RomM's own client. It runs from the Ports menu. On the table,
over SSH:

```bash
cd /tmp
curl -fLO https://github.com/rommapp/grout/releases/download/v5.4.1.0/Grout-Batocera-amd64.zip
echo "ed49a7ebe5b4e5b8f95b23a70db3adb00d05bff29e5b0d85ad04c3d014e00ee5  Grout-Batocera-amd64.zip" | sha256sum -c &&
  unzip -o Grout-Batocera-amd64.zip -d /userdata/roms/ports
curl http://127.0.0.1:1234/reloadgames
```

Start Grout from Ports, enter `https://romm.solgard.solutions` and pair it with your account. Map
each system to its existing folder. Pairing also registers the table for save sync, which is
the Y button in Grout's main menu.

Saves are matched by file name, so keep the names in RomM and on the table the same.

## Batocera v45 and later: built in

v45 has RomM support in the main menu, and Grout is no longer needed. Turn on RomM integration
under System Settings, then set the server and account in the new RomM menu. Games in the library
show up as cloud games and download when started. Save sync needs RomM 5.5 or later.

## Upgrades

The version and digest are pinned in `modules/romm.nix`. Read the release notes first: some
upgrades change the database, and going back then needs a restore.

## Restore

Restore `/var/lib/romm` and `/var/backup/postgresql/romm.sql.gz` from restic as in
[backups.md](backups.md), then:

```bash
systemctl stop podman-romm
sudo -u postgres dropdb romm
sudo -u postgres createdb -O romm romm
zcat romm.sql.gz | sudo -u postgres psql romm
systemctl start podman-romm
```
