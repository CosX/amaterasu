{ config, ... }:
let
  ghcrLogin = {
    registry = "ghcr.io";
    username = "CosX";
    passwordFile = config.sops.secrets.ghcr-password.path;
  };
in
{
  sops.secrets.ghcr-password = { };
  sops.secrets.convertx-env = { };

  virtualisation.oci-containers.containers = {
    blog = {
      image = "ghcr.io/cosx/blog:40@sha256:6e64038c2215f73bdd3aa76552cf5d973512d7decd0d09929dc3f76fd912ccb8";
      login = ghcrLogin;
      ports = [ "127.0.0.1:8101:80" ];
    };
    convertx = {
      image = "ghcr.io/c4illin/convertx:latest";
      ports = [ "127.0.0.1:8103:3000" ];
      environment.ACCOUNT_REGISTRATION = "false";
      environmentFiles = [ config.sops.secrets.convertx-env.path ];
      volumes = [ "/var/lib/convertx:/app/data" ];
    };
  };
  systemd.tmpfiles.rules = [ "d /var/lib/convertx 0750 root root -" ];

  homelab.vhosts = {
    blog.upstream = "http://127.0.0.1:8101";
    convertx.upstream = "http://127.0.0.1:8103";
    proxmox = {
      upstream = "https://192.168.1.2:8006";
      extraConfig = ''
        transport http {
          tls_insecure_skip_verify
        }
      '';
    };
  };
}
