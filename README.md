# amaterasu

NixOS configuration for a single-VM home lab on Proxmox: media stack, Immich, Home Assistant,
AdGuard, UniFi, monitoring, behind Caddy/ACME and a Cloudflare tunnel.

- `flake.nix` – entry point, `nixosConfigurations.homelab`
- `hosts/homelab/` – VM hardware, disk layout (disko), network
- `modules/` – one file per service
- `secrets/homelab.yaml` – sops-nix secrets, age-encrypted
- `docs/nixos-migration.md` – runbook for moving off the old Talos/k8s cluster

Deployed by [comin](https://github.com/nlewo/comin), which polls `main` and switches the host.

```bash
nix flake check
nixos-rebuild switch --flake .#homelab --target-host root@192.168.1.10
```
