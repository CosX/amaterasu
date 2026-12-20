{ pkgs, ... }:
{
  services.postgresql = {
    enable = true;
    package = pkgs.postgresql_17;
  };

  services.postgresqlBackup = {
    enable = true;
    databases = [ "immich" ];
    location = "/var/backup/postgresql";
  };
}
