#!/usr/bin/env bash
# Installs Uptime Kuma on the Pi. Run with sudo from this directory. Safe to run again.
set -euo pipefail
cd "$(dirname "$0")"
[ "$(id -u)" -eq 0 ] || { echo "Run with sudo"; exit 1; }
owner=${SUDO_USER:?Run with sudo from a normal user}
login=$(getent passwd "$owner" | cut -d: -f6)/uptime-kuma.txt
random() { od -An -N16 -tx1 /dev/urandom | tr -d ' \n'; }

command -v podman >/dev/null || { apt-get update -q; apt-get install -y -q podman; }

if [ ! -e "$login" ]; then
  install -m 600 -o "$owner" -g "$owner" /dev/null "$login"
  printf 'KUMA_USER=%s\nKUMA_PASS=%s\nNTFY_TOPIC=homelab-%s\n' "$owner" "$(random)" "$(random)" > "$login"
fi

install -d -m 700 /var/lib/uptime-kuma
install -D -m 644 uptime-kuma.container /etc/containers/systemd/uptime-kuma.container
podman pull docker.io/louislam/uptime-kuma:2.5.13
systemctl daemon-reload
systemctl restart uptime-kuma

for _ in $(seq 60); do curl -sf -o /dev/null http://127.0.0.1:3001/ && break; sleep 2; done
podman exec -i -w /app --env-file "$login" uptime-kuma node - < provision.js
systemctl --no-pager --lines=0 status uptime-kuma
echo "Done. Login and ntfy topic are in $login"
