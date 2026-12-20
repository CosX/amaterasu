{ config, ... }:
{
  sops.secrets.pgadmin-password.owner = "pgadmin";
  services.pgadmin = {
    enable = true;
    port = 5050;
    initialEmail = "karl@solgard.solutions";
    initialPasswordFile = config.sops.secrets.pgadmin-password.path;
    settings.DEFAULT_SERVER = "127.0.0.1";
  };
  homelab.vhosts.pgadmin.upstream = "http://127.0.0.1:5050";
}
