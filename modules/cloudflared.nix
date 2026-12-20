{ config, lib, ... }:
let
  # Route a public hostname through Caddy so TLS and routing stay in one place.
  viaCaddy = host: {
    service = "https://127.0.0.1:443";
    originRequest.originServerName = host;
  };
in
{
  sops.secrets.cloudflared-credentials = { };

  # Tunnel "very-nice-cluster". Same credentials as the k8s connector, so only
  # enable once that one is stopped, or Cloudflare load-balances across both.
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
