#!/usr/bin/env bash
set -euo pipefail

ns=$1 pvc=$2 dest=$3 owner=${4:-}
ctx=${KUBE_CONTEXT:-admin@talos-proxmox-cluster}
host=${NIXOS_HOST:-root@192.168.1.10}
pod="pvc-pull-${pvc:0:40}"
k() { kubectl --context "$ctx" -n "$ns" "$@"; }

k run "$pod" --restart=Never --image=alpine:3.20 --overrides "$(cat <<EOF
{"spec":{"containers":[{"name":"c","image":"alpine:3.20","command":["sleep","3600"],
  "volumeMounts":[{"name":"v","mountPath":"/v"}]}],
  "volumes":[{"name":"v","persistentVolumeClaim":{"claimName":"$pvc"}}]}}
EOF
)"
trap 'k delete pod "$pod" --wait=false >/dev/null' EXIT
k wait --for=condition=Ready "pod/$pod" --timeout=300s

ssh "$host" "mkdir -p '$dest'"
k exec "$pod" -- tar -C /v -cf - . | ssh "$host" "tar -C '$dest' -xpf -"
[ -n "$owner" ] && ssh "$host" "chown -R '$owner' '$dest'"
echo "copied $ns/$pvc -> $host:$dest"
