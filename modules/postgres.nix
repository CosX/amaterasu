{ pkgs, ... }:
{
  # One local PostgreSQL replaces the CNPG clusters. Services connect over the
  # unix socket with peer auth, so there are no DB passwords to manage.
  # immich's module adds its own database, user and vectorchord extension.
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
