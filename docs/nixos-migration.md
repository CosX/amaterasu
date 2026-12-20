# Talos → NixOS migration runbook

Target: one NixOS VM (`homelab`, 192.168.1.10) defined by `flake.nix`, `hosts/homelab/` and
`modules/` in this repo (`CosX/amaterasu`, public). Comin on the host pulls `main` and switches,
like Flux did; no token needed. The old k8s repo (`very-nice-clsuter`) stays private and keeps
running the cluster until cutover.

The three `homelab.cutover.*` flags in `hosts/homelab/default.nix` keep the new host from
fighting the cluster over shared things (DNS IP .66, Cloudflare tunnel, GPU/Zigbee) until you
flip them.

**Memory budget.** The Proxmox host has 30 GB usable, shared with the NAS. With all three
Talos VMs (3 × 8 GB) running only ~2 GB is available (`free -g` on 2026-12-20), so y8c is shut
down first and the new VM grows when the rest of Talos goes:

| after step | Talos VMs | homelab VM | host available (approx) |
|---|---|---|---|
| today | a59, pau, y8c (24 GB) | – | 2 GB |
| 0 free y8c | a59, pau (16 GB) | – | ~10 GB |
| 1 install | a59, pau (16 GB) | 7 GB | ~3 GB |
| 4 cutover | none | 16 GB (final) | ~11 GB |

Measured on k8s: apps use ~5–6 GB; the other ~8 GB is Kubernetes itself (apiserver ×3,
Cilium, Longhorn, Kepler, Flux). zram swap (`zramSwap` in `hosts/homelab/default.nix`) covers
spikes. If the host OOMs, the kernel kills the largest QEMU process: a Talos VM. Host swap
(7 GB) is a safety net, not capacity.

**Trade-off:** from step 0 until step 4, etcd runs on 2 of 3 members. If a59 or pau reboots or
crashes, the k8s API is down (running pods keep going). Rollback: boot y8c again. Aim to get
through steps 1–4 within a weekend or so.

```bash
C=admin@talos-proxmox-cluster        # your default kube context is a work cluster
H=root@192.168.1.10
```

## 0. Prep

- Install Nix on the Mac (Determinate installer) for `nix flake check` / nixos-anywhere.
- BE800: reserve/exclude 192.168.1.10 from the DHCP pool.
- Stop Flux reverting the scale-downs below: `flux --context $C suspend kustomization flux-system`.
- Free some cluster RAM: `kubectl --context $C -n monitoring delete helmrelease kepler` (~0.5 GB,
  nice-to-have only; suspended Flux won't recreate it).

### Free y8c

y8c has no hardware pinned to it, and only ~0.8 GB of app pods (immich-postgres, qbittorrent,
grafana, Flux/cert-manager bits); the rest of its 4 GB is per-node system pods that vanish with
it. a59 has ~2.6 GB spare, so they fit.

Longhorn: all 17 volumes with a replica on y8c have 3 replicas, so 2 copies stay; none live only
on y8c. With `replica-soft-anti-affinity=false` and no third node, Longhorn leaves them degraded
instead of rebuilding, so there's no rebuild memory spike (what caused the 2026-10-30 OOM).
`node-drain-policy=block-if-contains-last-replica` doesn't block, since y8c never has the last one.

immich-postgres (single instance) runs on y8c and its PDB blocks the drain. Open a CNPG
maintenance window so it moves; Longhorn reattaches the same PVC on the new node (~1 min of
Immich DB downtime):
```bash
kubectl --context $C -n longhorn-system get volumes.longhorn.io   # all healthy first
kubectl --context $C -n longhorn-system patch settings.longhorn.io concurrent-replica-rebuild-per-node-limit --type merge -p '{"value":"1"}'
kubectl --context $C -n immich patch cluster immich-postgres --type merge \
  -p '{"spec":{"nodeMaintenanceWindow":{"inProgress":true,"reusePVC":true}}}'
kubectl --context $C drain talos-y8c-6si --ignore-daemonsets --delete-emptydir-data
kubectl --context $C get pods -A -o wide | grep -v Running | grep -v Completed   # nothing stuck
kubectl --context $C -n longhorn-system get volumes.longhorn.io   # degraded, not faulted
```
Shut down talos-y8c-6si in Proxmox (keep the VM). Check `free -g` on the host: ~10 GB available.
If pau now sits close to 8 GB, also remove pgAdmin from k8s (0.26 GB; it's re-added on NixOS).

## 1. Create VM and install

Proxmox: q35, OVMF (UEFI, add EFI disk), CPU `host`, 6–8 cores, **7 GB RAM, ballooning off**
(grows to 16 GB in step 4), 150 GB virtio-scsi disk, vmbr0. Boot the NixOS minimal ISO, set a root password
in the console, note its DHCP IP.

```bash
mkdir -p /tmp/extra/var/lib/sops-nix && cp ../very-nice-cluster/age.key /tmp/extra/var/lib/sops-nix/key.txt
nix run github:nix-community/nixos-anywhere -- --flake .#homelab \
  --build-on remote --extra-files /tmp/extra root@<iso-ip>
rm -rf /tmp/extra
```

Check: `ssh $H systemctl --failed`, `ssh $H ls /srv/nas/videos/movies`, `ssh $H zramctl`,
`ssh $H systemctl status acme-solgard.solutions` (wildcard cert issued).

Test any vhost before DNS moves: `curl --resolve grafana.solgard.solutions:443:192.168.1.10 https://grafana.solgard.solutions`
(or add entries to `/etc/hosts`).

## 2. Stateless

blog, convertx (pull its PVC, below), homepage, grafana/prometheus, proxmox proxy:
already running after install. Grafana admin password: `sops -d --extract '["grafana-admin-password"]' secrets/homelab.yaml`.

## 3. Stateful, one at a time

Each move breaks the app's hostname until DNS follows: k8s AdGuard rewrites every host to
its own Cilium ingress IP. After moving an app, change its rewrite in k8s AdGuard (the sync
origin, which pushes to the Pi) to `192.168.1.10`, and for tunnelled hosts point the
`cloudflared` ConfigMap rule at `https://192.168.1.10:443` (keep `originServerName`) and
restart cloudflared. Flux is suspended, so these live edits stick.

Pattern: scale k8s workload to 0 → stop NixOS unit → `scripts/pvc-pull.sh` → start unit → check.

```bash
pull() { scripts/pvc-pull.sh "$@"; }
kubectl --context $C -n media scale deploy sonarr radarr prowlarr jellyseerr jellyfin --replicas=0
ssh $H systemctl stop sonarr radarr prowlarr seerr jellyfin
pull media sonarr-config     /var/lib/sonarr   media:media
pull media radarr-config     /var/lib/radarr   media:media
pull media prowlarr-config   /var/lib/prowlarr
pull media jellyseerr-config /var/lib/seerr
pull media jellyfin-config   /var/lib/jellyfin media:media
ssh $H systemctl start sonarr radarr prowlarr seerr jellyfin
```

Wipe each destination first (`find /var/lib/<app>/ -mindepth 1 -delete`) so the empty
first-boot state doesn't mix with the copy.

Jellyfin moves before the GPU does (step 4). Until then set Dashboard → Playback →
Hardware acceleration to **None**, or NVENC transcodes fail. Direct play is unaffected.
The official image stored `<TranscodingTempPath>/cache/transcodes` in
`config/encoding.xml`; Jellyfin won't start until that points at `/var/cache/jellyfin/transcodes`.
The database also keeps container paths: the library root (`BaseItems.Path` =
`/config/root/default`) and every image (`BaseItemImageInfos.Path` = `/config/metadata/...`).
With Jellyfin stopped, rewrite the `/config/` prefix to `/var/lib/jellyfin/` in
`BaseItemImageInfos.Path`, `BaseItems.Path` and inside `BaseItems.Data`, or the first library
scan drops the libraries from the home screen.

Then point the apps at each other via localhost (cluster DNS names like `prowlarr.media`
and `qbittorrent:80` are gone): qBittorrent `127.0.0.1:8090`, FlareSolverr
`http://127.0.0.1:8191`, Sonarr `:8989`, Radarr `:7878`, Prowlarr `:9696`, Jellyfin `:8096`.
That covers the download client in Sonarr, Radarr and Prowlarr, the indexer base URLs in
Sonarr and Radarr, Prowlarr's apps and FlareSolverr proxy, and Seerr's `settings.json`
(stop seerr before editing). Library paths are unchanged.

qBittorrent + gluetun:
```bash
kubectl --context $C -n media scale deploy qbittorrent flaresolverr --replicas=0
ssh $H systemctl stop podman-qbittorrent podman-gluetun
pull media qbitt-config   /var/lib/qbittorrent media:media
pull media gluetun-config /var/lib/gluetun
ssh $H systemctl start podman-gluetun podman-qbittorrent podman-flaresolverr
```

Others:
| k8s | NixOS dest | unit |
|---|---|---|
| `syncthing/config-syncthing-0` (NFS) | `/var/lib/syncthing` owner `syncthing:syncthing` | syncthing |
| `pgadmin/pgadmin` | skip; re-add server `/run/postgresql` in UI | pgadmin |
| `convertx/convertx-data` | `/var/lib/convertx` | podman-convertx |
| `default/adguard-pvc` | `/var/lib/AdGuardHome` (step 4) | adguardhome |
| `default/home-assistant-config-root` | `/var/lib/home-assistant` (step 4) | podman-home-assistant |

Syncthing: only the config matters (device ID and keys). On k8s the folders (`Sync`, `Obsidian`)
lived on the container's own disk and re-synced from peers after each restart; the 400 Gi data
PVC is empty. Copy only `cert.pem`, `key.pem`, `https-*.pem` and `config.xml` (the v1
index DB is useless to Syncthing 2 with new paths), rewrite the folder paths in `config.xml`
to `/srv/nas/syncthing/<name>`, create `<path>/.stfolder`, then start. Scale the k8s
StatefulSet to 0 first: two instances with one device ID fight over connections.

### Databases

n8n is not migrated (dropped along with Authelia).

Immich (k8s is v3.4.2 on PG 16, nixpkgs has 3.4.3 on PG 17 with vchord 1.1; forward migrations run on start; `modules/immich.nix`
asserts nixpkgs never drops below the k8s version. Don't bump the k8s image before this step):
```bash
kubectl --context $C -n immich scale deploy immich-server immich-machine-learning --replicas=0
ssh $H systemctl stop immich-server immich-machine-learning
kubectl --context $C -n immich exec immich-postgres-1 -c postgres -- pg_dump -U postgres -Fc immich \
  | ssh $H 'cat > /root/immich-k8s.dump'
# Fresh DB from the NixOS module (owner, extensions at nixpkgs versions), then restore
# everything except the extensions themselves, as the immich role.
ssh $H 'pg_restore -l /root/immich-k8s.dump | grep -vE " EXTENSION | COMMENT - EXTENSION " \
          | install -o postgres -m 600 /dev/stdin /run/immich.list
        sudo -u postgres dropdb immich && systemctl restart postgresql-setup
        sudo -u postgres pg_restore -d immich --no-owner --role=immich --single-transaction \
          --exit-on-error -L /run/immich.list < /root/immich-k8s.dump'
ssh $H 'systemd-run --unit=immich-chown chown -R immich:immich /srv/nas/immich'  # NAS has no root_squash
ssh $H systemctl start immich-server immich-machine-learning
ssh $H journalctl -u immich-server | grep -i 'media location'   # /data -> /srv/nas/immich path rewrite
```

UniFi (same 10.6.109 / mongo 7.0.50 both sides, so no UI restore needed): scale k8s `unifi`
to 0, `mongodump --archive --gzip` from `unifi-mongodb-0` (root creds from its env), and on
the VM stop podman-unifi and `mongorestore --drop --nsInclude 'unifi*.*'` into unifi-mongo.
From the k8s `config-unifi-0` volume copy `data/system.properties` and `data/keystore`, but
keep the VM's `db.mongo.uri`/`statdb.mongo.uri` lines (k8s host and password). The k8s
`uuid` keeps UI.com remote access. Devices inform to `http://unifi:8080/inform`, so flipping
the `unifi` rewrite in AdGuard to .10 moves them; the controller then pins them to the IP.
Devices re-inform to the new IP; if not, `set-inform http://192.168.1.10:8080/inform` via SSH on each.

## 4. Cutover: hardware + network (one window, ~45 min)

a59 and pau go down together, which ends k8s. Clients get DNS from `.66` then `.58`; the Pi
keeps answering while `.66` moves, so the LAN mostly keeps DNS. Down for the window: Home
Assistant (and Zigbee), external access through the tunnel, Jellyfin transcoding.

Facts this relies on: GPU is an RTX 2080 at `0000:01:00` on talos-a59-40s (Turing, fine on the
nixpkgs 620 driver). Zigbee is the Sonoff Dongle Plus V2 on talos-pau-j3o; ZHA's config entry
opens `/dev/ttyACM0`, which `home-assistant.nix` maps the stick to. HA has no `http:` block yet.

Before the window (done 2026-12-20): cutover system pre-built on the VM, so nothing compiles
during the window.

**A. Pull the last state (Claude, ~10 min). From here HA, `.66` and the tunnel are down.**
```bash
kubectl --context $C -n default scale deploy home-assistant adguard-deployment adguardhome-sync cloudflared --replicas=0
scripts/pvc-pull.sh default home-assistant-config-root /var/lib/home-assistant/   # wipe dest first
scripts/pvc-pull.sh default adguard-pvc /var/lib/AdGuardHome/                     # wipe dest first
kubectl --context $C -n default delete svc adguard-service   # releases .66 from Cilium L2
```
- HA: add `127.0.0.1` and `::1` to `trusted_proxies` in `.storage/http` (HA stop first). HA
  migrated its `http:` YAML into that file, so editing `configuration.yaml` does nothing.
- AdGuard `AdGuardHome.yaml`: replace the per-host rewrites with `*.solgard.solutions` and
  `unifi` → `192.168.1.10` (drops dead n8n/longhorn/openclaw/ollama/flaresolverr entries).
- Set `homelab.cutover.{dns,tunnel,hardware} = true`, commit, rsync, `nixos-rebuild boot`
  (applies at the next boot, so `.66` isn't claimed early). User pushes so comin agrees.

**B. Proxmox (user, ~10 min).**
1. Shut down talos-a59-40s and talos-pau-j3o. On all three Talos VMs: Options → Start at boot = No
   (two VMs can't hold the GPU, and a59 grabbing it at host boot would block homelab).
2. Shut down homelab. Hardware:
   - Add → PCI Device → `0000:01:00` (RTX 2080), All Functions on, PCI-Express on if the
     machine type is q35. Copy the settings from a59's PCI entry if unsure.
   - Add → USB Device → Use USB Vendor/Device ID → the Sonoff dongle.
   - Memory 16384 MiB, Ballooning off (passthrough pins all guest RAM anyway).
3. Start homelab.

**C. Verify (Claude, ~15 min).**
- `ip a` has `.66`; `dig @192.168.1.66 example.com`, `dig @192.168.1.66 home.solgard.solutions` → .10.
- Pi picks up the wildcard from the VM's adguardhome-sync within 5 min.
- `nvidia-smi`; Jellyfin `encoding.xml` back to `<HardwareAccelerationType>nvenc`, restart, test a transcode.
- `/dev/serial/by-id/*Sonoff*` exists, HA starts, ZHA devices online, `home.solgard.solutions` 200.
- cloudflared up; blog/home/immich from mobile data.
- `free -g`; no failed units.

**Rollback** (if GPU/USB or `.66` misbehave): shut down homelab, remove the PCI/USB devices,
start a59 + pau; k8s scales back up (`kubectl scale ... --replicas=1`, recreate `adguard-service`
via `kubectl apply -k adguard/`), set the flags back to false.

Done 2026-12-20 23:15. All checks above passed; NVENC verified with a test encode.

## 5. Decommission

- Talos VMs are all stopped (not deleted). Keep homelab at 16 GB; leaves ~11 GB for Proxmox + NAS.
  Check after a few days: `ssh $H free -g; zramctl`. Grow only if zram is in steady use.
- After a week stable: delete Talos VMs, archive the private `very-nice-clsuter` repo, move
  `age.key` next to this repo (gitignored) and drop the `../very-nice-cluster/` paths here.
- Rotate the secrets copied over (Cloudflare token, ProtonVPN, AdGuard, ghcr, Grafana). They
  are encrypted in this public repo, but the age key is the same one the old cluster used.
- Revoke the old `flux bootstrap` PAT if it still exists.
