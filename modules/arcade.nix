# The arcade cocktail table: a laptop running Batocera, not managed by Nix.
# See docs/arcade.md.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homelab.arcade;
  stateDir = "/var/lib/arcade";

  pull = pkgs.writeShellApplication {
    name = "arcade-pull";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.netcat
      pkgs.openssh
      pkgs.rsync
    ];
    text = ''
      host="''${1:?usage: arcade-pull <address>}"
      cd "''${STATE_DIRECTORY:?}"
      mkdir -p data

      if [ ! -f id_ed25519 ]; then
        ssh-keygen -q -t ed25519 -N "" -C arcade-pull@homelab -f id_ed25519
      fi

      # The table is off most of the time. That is not an error.
      if ! nc -z -w 5 "$host" 22; then
        echo "$host is off, nothing to do"
        exit 0
      fi

      # No --delete: a save that disappears from the table stays here.
      rsync -rt --timeout=60 \
        -e "ssh -i $PWD/id_ed25519 -o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$PWD/known_hosts" \
        "root@$host:/userdata/saves" \
        "root@$host:/userdata/system/batocera.conf" \
        data/
      echo "pulled saves and settings from $host"
    '';
  };

  homeAssistantPackage = (pkgs.formats.yaml { }).generate "arcade.yaml" {
    sensor = [
      {
        platform = "rest";
        name = "Arcade game";
        unique_id = "arcade_game";
        resource = "http://${cfg.address}:1234/runningGame";
        value_template = "{{ value_json.name | default('None') }}";
        scan_interval = 60;
      }
    ];
    rest_command = {
      arcade_notify = {
        url = "http://${cfg.address}:1234/notify";
        method = "post";
        content_type = "text/plain";
        payload = "{{ message }}";
      };
      arcade_reload_games.url = "http://${cfg.address}:1234/reloadgames";
    };
  };
in
{
  options.homelab.arcade.address = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "Fixed IP of the arcade table. Everything here is off while this is null.";
  };

  config = lib.mkIf (cfg.address != null) {
    systemd.services.arcade-pull = {
      description = "Copy saves and settings from the arcade table";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${lib.getExe pull} ${cfg.address}";
        StateDirectory = "arcade";
        StateDirectoryMode = "0700";
        UMask = "0077";
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        NoNewPrivileges = true;
      };
    };
    systemd.timers.arcade-pull = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "hourly";
        RandomizedDelaySec = "5m";
      };
    };

    # Picked up by the nightly restic run in backup.nix
    services.restic.backups.nas.paths = [ stateDir ];

    virtualisation.oci-containers.containers.home-assistant.volumes = [
      "${homeAssistantPackage}:/config/packages/arcade.yaml:ro"
    ];
  };
}
