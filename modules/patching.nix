# Restarts the host when a new kernel is waiting. See docs/patching.md.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  rebootIfNeeded = pkgs.writeShellApplication {
    name = "reboot-if-needed";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.gnugrep
      pkgs.gnused
      config.systemd.package
    ];
    text = ''
      changed=
      # kernel-modules includes the NVIDIA driver
      for part in kernel kernel-modules; do
        if [ "$(readlink -f /run/booted-system/$part)" != "$(readlink -f /run/current-system/$part)" ]; then
          changed="$changed $part"
        fi
      done
      if [ -z "$changed" ]; then
        echo "The running kernel is current"
        exit 0
      fi

      # A system started with "nixos-rebuild test" is not the one that would boot. Ask the boot
      # loader, because comin does not use the default system profile.
      entry=$(sed -n 's/^default //p' /boot/loader/loader.conf)
      if ! grep -qF "init=$(readlink -f /run/current-system)/init " "/boot/loader/entries/$entry"; then
        echo "The running system is not the boot default, not rebooting" >&2
        exit 1
      fi

      while [ "$(systemctl show -P ActiveState restic-backups-nas.service)" = activating ]; do
        echo "Waiting for the restic backup"
        sleep 60
      done

      echo "Rebooting, changed:$changed"
      curl --silent --show-error --max-time 10 --output /dev/null \
        -d "Rebooting for updates:$changed" \
        "http://${config.services.ntfy-sh.settings.listen-http}/homelab" || true
      systemctl reboot
    '';
  };
in
{
  systemd.services.reboot-if-needed = {
    description = "Reboot when a new kernel is waiting";
    # A deploy must never start or restart this
    restartIfChanged = false;
    serviceConfig = {
      Type = "oneshot";
      ExecStart = lib.getExe rebootIfNeeded;
      TimeoutStartSec = "3h";
    };
  };

  # After restic (03:00) and the Proxmox backup (Sunday 05:30)
  systemd.timers.reboot-if-needed = {
    wantedBy = [ "timers.target" ];
    timerConfig.OnCalendar = "Sun 07:00";
  };
}
