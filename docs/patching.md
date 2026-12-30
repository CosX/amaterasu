# Patching

[Renovate](https://docs.renovatebot.com) opens pull requests for new versions on Fridays and
Saturdays. The rules are in `renovate.json`. A merge to `main` deploys to the host, so a pull
request only merges itself after CI has built the whole system.

These are new versions, not only security fixes. `nixos-unstable` mixes both.

| What | Merged by |
|---|---|
| `flake.lock`: NixOS, the kernel and every service from nixpkgs | itself |
| Gluetun, qBittorrent, FlareSolverr: patch versions and rebuilt images, 3 days old | itself |
| GitHub Actions, except major versions, 3 days old | itself |
| Home Assistant, UniFi, MongoDB, RomM | hand, they hold data and may not roll back |
| ConvertX, adguardhome-sync | hand, ghcr.io reports no push time so there is no 3-day wait |
| Minor and major versions of any image | hand |

CI proves that the system builds, not that it works. Pushes straight to `main` are only
evaluated, not built. The alerts in `modules/alerts.nix` cover failed units and sites that are
down.

## Not covered

- Immich: pinned to one nixpkgs commit until `nixos-unstable` has 4.0.1. It gets no fixes until
  the pin in `flake.nix` is moved or removed.
- The blog image: pinned by the blog's own workflow.
- The Raspberry Pi (its OS, Uptime Kuma and AdGuard), the arcade table and Proxmox.

## Reboots

`reboot-if-needed` runs on Sundays at 07:00, after both backups. It reboots only if the kernel or
its modules, NVIDIA driver included, differ from the ones that are running. DNS on 192.168.1.66,
Home Assistant and everything else on the host are down for a few minutes. It sends a message to
the `homelab` topic on ntfy first.

After an NVIDIA driver update, hardware transcoding may fail until that reboot. To reboot sooner:

```bash
systemctl start reboot-if-needed
```

## Undo an update

Revert the merge commit on `main` and push. This does not undo database migrations. For those,
restore from [backups](backups.md).

## Pause

Close the pull request to skip one version, or set `"enabled": false` in `renovate.json` to stop
everything.
