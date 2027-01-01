{
  config,
  lib,
  pkgs,
  ...
}:
let
  staging = "/var/backup/state";

  sqliteDbs = [
    "/var/lib/home-assistant/home-assistant_v2.db"
    "/var/lib/home-assistant/zigbee.db"
    "/var/lib/jellyfin/data/jellyfin.db"
    "/var/lib/sonarr/sonarr.db"
    "/var/lib/radarr/radarr.db"
    "/var/lib/bazarr/db/bazarr.db"
    "/var/lib/private/prowlarr/prowlarr.db"
    "/var/lib/private/seerr/db/db.sqlite3"
    "/var/lib/private/pgadmin/pgadmin4.db"
    "/var/lib/grafana/data/grafana.db"
    "/var/lib/convertx/mydb.sqlite"
  ];
in
{
  sops.secrets.restic-password.sopsFile = ../secrets/restic.yaml;

  services.restic.backups.nas = {
    repository = "/srv/backup/restic";
    passwordFile = config.sops.secrets.restic-password.path;
    initialize = true;

    paths = [
      "/srv/nas/immich"
      "/srv/nas/smb"
      "/srv/nas/syncthing"
      "/var/backup/postgresql"
      staging
      "/var/lib/bazarr"
      "/var/lib/convertx"
      "/var/lib/grafana"
      "/var/lib/home-assistant"
      "/var/lib/jellyfin"
      "/var/lib/private/AdGuardHome"
      "/var/lib/private/pgadmin"
      "/var/lib/private/prowlarr"
      "/var/lib/private/seerr"
      "/var/lib/qbittorrent"
      "/var/lib/radarr"
      "/var/lib/sonarr"
      "/var/lib/syncthing"
      "/var/lib/unifi"
    ];

    exclude = [
      "/srv/nas/immich/thumbs"
      "/srv/nas/immich/encoded-video"
      "/var/backup/postgresql/*.prev.sql.gz"
      "/var/lib/grafana/plugins"
      "/var/lib/jellyfin/log"
      "/var/lib/private/AdGuardHome/data/querylog.json*"
      "/var/lib/syncthing/index-v2"
    ]
    ++ lib.concatMap (db: [
      db
      "${db}-wal"
      "${db}-shm"
    ]) sqliteDbs;

    backupPrepareCommand = ''
      set -euo pipefail
      umask 077
      rm -rf ${staging}
      mkdir -p ${staging}

      for db in ${lib.escapeShellArgs sqliteDbs}; do
        mkdir -p "${staging}$(dirname "$db")"
        ${lib.getExe pkgs.sqlite} -cmd ".timeout 30000" "$db" ".backup '${staging}$db'"
      done

      ${lib.getExe config.virtualisation.podman.package} exec unifi-mongo sh -c \
        'exec mongodump --quiet --archive --authenticationDatabase admin \
          -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD"' \
        > ${staging}/unifi-mongo.archive
    '';

    pruneOpts = [
      "--group-by host"
      "--keep-daily 7"
      "--keep-weekly 4"
      "--keep-monthly 6"
    ];
    checkOpts = [ "--read-data-subset=2%" ];

    timerConfig = {
      OnCalendar = "03:00";
      Persistent = true;
    };
  };

  systemd.services.restic-backups-nas = {
    unitConfig.RequiresMountsFor = [
      "/srv/backup/restic"
      "/srv/nas/immich"
      "/srv/nas/smb"
      "/srv/nas/syncthing"
    ];
    serviceConfig.Nice = 10;
  };
}
