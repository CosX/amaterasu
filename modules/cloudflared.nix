{ config, lib, ... }:
let
  viaCaddy = host: {
    service = "https://127.0.0.1:443";
    originRequest.originServerName = host;
  };
in
{
  sops.secrets.cloudflared-credentials = { };

  services.cloudflared = lib.mkIf config.homelab.cutover.tunnel {
    enable = true;
    tunnels."9ca20c7a-49c0-413e-8cfa-47ae822706fa" = {
      credentialsFile = config.sops.secrets.cloudflared-credentials.path;
      default = "http_status:404";
      ingress = {
        "blog.solgard.solutions" = viaCaddy "blog.solgard.solutions";
        "home.solgard.solutions" = viaCaddy "home.solgard.solutions";
        "immich.solgard.solutions" = viaCaddy "immich.solgard.solutions";
      };
    };
  };
}
