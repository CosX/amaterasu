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
      image = "ghcr.io/cosx/blog:41@sha256:63b82c0f878cb1a4fb56734af5e31da7f9d039e12259a8c3d72763f4c561cd06";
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
