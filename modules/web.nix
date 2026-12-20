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
      image = "ghcr.io/cosx/blog:latest";
      login = ghcrLogin;
      ports = [ "127.0.0.1:8101:80" ];
    };
    cube-site = {
      image = "ghcr.io/cosx/cube-site:latest";
      login = ghcrLogin;
      ports = [ "127.0.0.1:8102:8080" ];
      environment.ASPNETCORE_ENVIRONMENT = "Production";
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
    # Self-signed cert on the Proxmox host.
    proxmox = {
      upstream = "https://192.168.1.2:8006";
      extraConfig = ''
        transport http {
          tls_insecure_skip_verify
        }
      '';
    };
  };
  # cube-site had no ingress in k8s either; reachable on 127.0.0.1:8102 only.
}
