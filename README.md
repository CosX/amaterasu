<div align="center">

<img src="docs/assets/logo.svg" alt="" width="128" height="128">

# amaterasu

[![Flake check](https://github.com/CosX/amaterasu/actions/workflows/check.yml/badge.svg?branch=main)](https://github.com/CosX/amaterasu/actions/workflows/check.yml)
[![NixOS unstable](https://img.shields.io/badge/NixOS-unstable-5277C3?logo=nixos&logoColor=white)](flake.nix)
[![Deployed by comin](https://img.shields.io/badge/deployed%20by-comin-e8432e)](https://github.com/nlewo/comin)
[![Secrets: sops-nix](https://img.shields.io/badge/secrets-sops--nix-1d2440)](https://github.com/Mic92/sops-nix)
[![Last deploy](https://img.shields.io/github/last-commit/CosX/amaterasu?label=last%20deploy)](https://github.com/CosX/amaterasu/commits/main)
[![License: MIT](https://img.shields.io/badge/license-MIT-f6b73c)](LICENSE)

</div>

NixOS config for my home lab. Everything runs on one VM (`homelab`, 192.168.1.10) on a
Proxmox box with 32 GB of RAM that also serves NFS.

It used to be a three-node Talos Kubernetes cluster. That worked, but about 8 GB of RAM
went to Kubernetes itself (three API servers, Cilium, Longhorn) to run things that never
needed more than one node. I wanted to keep the part I liked, a git repo that describes the
whole machine, and drop the rest.

The name is a pun on my surname. Solgård is Norwegian for roughly "sun farm", and
Amaterasu is the sun goddess in Shinto, so the machine that runs the house got her name.

## What runs on it

| Area | Services |
|---|---|
| Media | Jellyfin (NVENC on a passed-through NVIDIA card), Sonarr, Radarr, Bazarr, Prowlarr, Seerr, qBittorrent behind Gluetun, FlareSolverr |
| Photos | Immich and its machine-learning service |
| Home | Home Assistant (container, Zigbee stick passed through), UniFi Network with MongoDB 7 |
| DNS | AdGuard Home, which copies its config to a second AdGuard on a Raspberry Pi every 5 minutes |
| Games | RomM, the library for the arcade table ([details](docs/romm.md)) |
| Files | Syncthing, ConvertX |
| Monitoring | Prometheus with node and blackbox exporters, Grafana, Alertmanager sending to ntfy. Uptime Kuma on the Raspberry Pi watches this machine from outside |
| Web | My blog, a Homepage dashboard, a proxy to the Proxmox UI |
| Databases | PostgreSQL 17 with a nightly dump of the Immich and RomM databases, pgAdmin |
| Backups | restic every night, a Proxmox backup of the VM every week ([details](docs/backups.md)) |

Most of these are plain NixOS modules. Home Assistant, UniFi, RomM, qBittorrent, Gluetun,
FlareSolverr, adguardhome-sync and my blog run as Podman containers. UniFi is a container
because nixpkgs only has MongoDB 7 as a source build, and compiling it ran this VM out of
memory.

Caddy serves `*.solgard.solutions` with one wildcard certificate from Let's Encrypt
(DNS-01 through Cloudflare). Only the blog is public, through a Cloudflare tunnel, so the
router has no port forwards. Away from home I reach the rest over Tailscale. Media, the photo library and Syncthing folders stay on the NAS
and are mounted over NFS. The VM disk only holds service state under `/var/lib`.

## Layout

```
flake.nix               inputs: nixpkgs (unstable), disko, sops-nix, comin
hosts/homelab/
  default.nix           host settings, cutover flags, comin, zram
  disko.nix             disk layout: GPT, 512M ESP, ext4 root on /dev/sda
  hardware.nix          Proxmox guest (q35, OVMF)
  network.nix           static IP, firewall
modules/                one file per service
secrets/homelab.yaml    sops-nix secrets, encrypted with age
secrets/restic.yaml     restic repository password, encrypted the same way
secrets/romm.yaml       RomM session key, encrypted the same way
renovate.json           update rules for flake inputs, images and actions
scripts/pi/             Uptime Kuma for the Raspberry Pi, installed with setup.sh
scripts/proxmox/        security updates and alerts for the Proxmox host, installed with setup.sh
scripts/pvc-pull.sh     copies a Kubernetes PVC onto this host during the migration
docs/nixos-migration.md the migration runbook
docs/backups.md         what is backed up and how to restore it
docs/patching.md        automatic updates and reboots
docs/romm.md            the game library, and connecting Batocera to it
docs/arcade.md          the arcade table: setup, saves backup, Home Assistant
```

To put a service behind Caddy, set one option in its module:

```nix
homelab.vhosts.grafana.upstream = "http://127.0.0.1:3001";
```

`modules/proxy.nix` turns that into `grafana.solgard.solutions` with the wildcard cert.

## Deploying

[comin](https://github.com/nlewo/comin) runs on the host. It polls `main` every minute and
switches to the new config when a commit lands, so pushing to `main` is the deploy. The repo
is public, so comin needs no token.

To deploy by hand, or to try a change before pushing:

```bash
nix flake check
nixos-rebuild switch --flake .#homelab --target-host root@192.168.1.10
```

The first install used [nixos-anywhere](https://github.com/nix-community/nixos-anywhere)
against the NixOS ISO. The steps are in [the runbook](docs/nixos-migration.md).

## Uptime Kuma on the Pi

The Pi (192.168.1.58) is not managed by Nix. Copy `scripts/pi` there and run
`sudo bash setup.sh`. It installs Podman, starts Uptime Kuma on port 3001 and adds the monitors.
Alerts go to a random topic on the public ntfy.sh, because the ntfy on this machine is down
whenever the machine is. The login and the topic are in `~/uptime-kuma.txt` on the Pi.

The monitors are only added on the first run. After that, change them in the web UI.

## Secrets

`secrets/homelab.yaml` is encrypted with [sops](https://github.com/getsops/sops) for a
single age key. The host reads that key from `/var/lib/sops-nix/key.txt`, put there during
install. The key is not in this repo, and the file is only safe to publish because of that.

```bash
SOPS_AGE_KEY_FILE=path/to/age.key sops secrets/homelab.yaml
```

## Migration from Kubernetes

The move off the Talos cluster finished on 20 December 2026. The services now run on this host, and
the cluster is shut down. [The runbook](docs/nixos-migration.md) records how each service and its
data moved, and lists the cleanup steps for the old cluster.

The three `homelab.cutover.*` flags in `hosts/homelab/default.nix` date from when both systems ran
side by side. They are all on and should stay on: turning one off makes this host give up the
AdGuard IP (`dns`), the Cloudflare tunnel (`tunnel`) or the GPU and Zigbee stick (`hardware`).

Immich can't be downgraded once its database has been migrated. `modules/immich.nix` checks the
version at eval time, so keep that assertion and raise it after each major upgrade.
