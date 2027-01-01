# RomM, the game library behind the arcade table. See docs/romm.md.
{ config, ... }:
let
  image = "docker.io/rommapp/romm:5.5.2@sha256:2a25d29b01e74189b6d64565a9a71ca4c5bd578a2acf45abdc13477599da7076";
  stateDir = "/var/lib/romm";
  uid = 1058;
  port = 8104;
in
{
  sops.secrets.romm-env.sopsFile = ../secrets/romm.yaml;

  users.groups.romm.gid = uid;
  users.users.romm = {
    isSystemUser = true;
    inherit uid;
    group = "romm";
  };

  services.postgresql = {
    ensureDatabases = [ "romm" ];
    ensureUsers = [
      {
        name = "romm";
        ensureDBOwnership = true;
      }
    ];
  };
  services.postgresqlBackup.databases = [ "romm" ];
  services.restic.backups.nas = {
    paths = [ stateDir ];
    # Covers and screenshots, downloaded again by a scan
    exclude = [
      "${stateDir}/resources"
      "${stateDir}/redis"
    ];
  };

  virtualisation.oci-containers.containers.romm = {
    inherit image;
    user = "${toString uid}:${toString uid}";
    ports = [ "127.0.0.1:${toString port}:8080" ];
    environment = {
      TZ = "Europe/Oslo";
      ROMM_BASE_URL = "https://romm.solgard.solutions";
      ROMM_SESSION_SECURE_COOKIE = "true";

      ROMM_DB_DRIVER = "postgresql";
      # The socket logs in by Unix user. RomM refuses to start without a password, but it is not used.
      DB_HOST = "/run/postgresql";
      DB_PORT = "5432";
      DB_NAME = "romm";
      DB_USER = "romm";
      DB_PASSWD = "unused";

      # Matches games by file hash. Needs no account.
      HASHEOUS_API_ENABLED = "true";
      # Picks up ROMs copied in outside the web UI
      ENABLE_RESCAN_ON_FILESYSTEM_CHANGE = "true";
    };
    environmentFiles = [ config.sops.secrets.romm-env.path ];
    volumes = [
      "/run/postgresql:/run/postgresql"
      "${stateDir}/library:/romm/library"
      "${stateDir}/assets:/romm/assets"
      "${stateDir}/config:/romm/config"
      "${stateDir}/resources:/romm/resources"
      "${stateDir}/redis:/redis-data"
    ];
    extraOptions = [
      "--cap-drop=ALL"
      "--security-opt=no-new-privileges"
    ];
  };

  systemd.services.podman-romm = {
    after = [
      "postgresql.service"
      "postgresql.target"
    ];
    # A PostgreSQL restart replaces the socket directory, so RomM has to restart with it
    requires = [
      "postgresql.service"
      "postgresql.target"
    ];
  };

  systemd.tmpfiles.rules = map (dir: "d ${stateDir}${dir} 0750 romm romm -") [
    ""
    "/library"
    "/library/roms"
    "/library/bios"
    "/assets"
    "/config"
    "/resources"
    "/redis"
  ];

  homelab.vhosts.romm.upstream = "http://127.0.0.1:${toString port}";
}
