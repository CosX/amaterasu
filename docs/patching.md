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
- The Raspberry Pi (its OS, Uptime Kuma and AdGuard) and the arcade table.

## Reboots

`reboot-if-needed` runs on Sundays at 07:00, after both backups. It reboots only if the kernel or
its modules, NVIDIA driver included, differ from the ones that are running. DNS on 192.168.1.66,
Home Assistant and everything else on the host are down for a few minutes. It sends a message to
the `homelab` topic on ntfy first.

After an NVIDIA driver update, hardware transcoding may fail until that reboot. To reboot sooner:

```bash
systemctl start reboot-if-needed
```

## Proxmox

The Proxmox host is Debian and not managed by Nix. Copy the script there and run it. It is safe to
run again:

```bash
scp -r scripts/proxmox root@192.168.1.2:
ssh root@192.168.1.2 bash proxmox/setup.sh
```

It sets up:

- Debian security fixes, installed every day by `unattended-upgrades`. It never reboots.
- Messages to the `homelab` topic on ntfy when packages are waiting, when a VM backup fails, and
  for mail to root, which is where SMART and ZFS report disk errors. This replaces the default
  email alerts, which always bounced.

ntfy runs on the homelab VM, so nothing arrives while the VM or Proxmox is down. Uptime Kuma on the
Pi covers that.

Proxmox packages, the kernel, QEMU and ZFS are upgraded by hand, about once a month. They come from
the no-subscription repository, which is tested less, and a bad kernel takes down the VM, the NAS
and the backups together. Use `full-upgrade`, because a plain `upgrade` can leave Proxmox half
updated:

```bash
apt update && apt full-upgrade
```

Then reboot if there is a new kernel or QEMU. Everything in the house is down until the VM is back.
If the new kernel does not work, choose the old one in the boot menu, then keep it with
`proxmox-boot-tool kernel pin <version>`.

## Undo an update

Revert the merge commit on `main` and push. This does not undo database migrations. For those,
restore from [backups](backups.md).

## Pause

Close the pull request to skip one version, or set `"enabled": false` in `renovate.json` to stop
everything.
