#!/usr/bin/env bash
# Sets up security updates and ntfy alerts on the Proxmox host. Run as root from this directory.
# Safe to run again. It never upgrades Proxmox itself and never reboots.
set -euo pipefail
cd "$(dirname "$0")"
[ "$(id -u)" -eq 0 ] || { echo "Run as root"; exit 1; }
command -v pvesh >/dev/null || { echo "This is not a Proxmox host"; exit 1; }

ntfy_host=ntfy.solgard.solutions
ntfy_ip=192.168.1.10
api=/cluster/notifications
b64() { printf '%s' "$1" | base64 -w0; }

# Creates the entry, or updates it if it is there
upsert() {
  local path=$1 name=$2
  shift 2
  if pvesh get "$path/$name" >/dev/null 2>&1; then
    pvesh set "$path/$name" "$@"
  else
    pvesh create "$path" --name "$name" "$@"
  fi
}

echo "== Debian security updates"
dpkg -s unattended-upgrades >/dev/null 2>&1 || {
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends unattended-upgrades
}
install -m 644 52unattended-upgrades-local /etc/apt/apt.conf.d/52unattended-upgrades-local
systemctl enable --now apt-daily.timer apt-daily-upgrade.timer

echo "== Alerts to ntfy"
# This host uses public DNS, where the name does not exist
grep -qF "$ntfy_host" /etc/hosts || echo "$ntfy_ip $ntfy_host" >> /etc/hosts

# Only the title: ntfy limits the message size, and backup logs are longer
upsert $api/endpoints/webhook ntfy \
  --method post \
  --url "https://$ntfy_host/homelab" \
  --header "name=Title,value=$(b64 Proxmox)" \
  --body "$(b64 '{{ title }}')" \
  --comment "homelab topic on ntfy"

# system-mail is mail to root: SMART and ZFS errors, and failed unattended upgrades
upsert $api/matchers ntfy-updates-and-mail \
  --match-field 'regex:type=^(package-updates|system-mail)$' \
  --target ntfy --comment "Pending updates and mail to root"
upsert $api/matchers ntfy-errors \
  --match-severity error \
  --target ntfy --comment "Errors, such as a failed VM backup"

# Mail from here to the outside always bounces. The bounce goes to root, which would send it out
# again, so turn that route off before making mail to root work.
pvesh set $api/matchers/default-matcher --disable 1
[ -e /etc/aliases.db ] || newaliases

# Without a subscription, Proxmox does not report pending updates by default
pvesh set /cluster/options --notify package-updates=always

pvesh create $api/targets/ntfy/test
printf 'Subject: Test of mail to root\n\nSent by setup.sh\n' | /usr/sbin/sendmail root
echo "Done. Two test messages should be in the homelab topic, one of them sent as mail to root."
