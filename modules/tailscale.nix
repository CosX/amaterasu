{ config, ... }:
let
  flags = [
    "--accept-dns=false"
    "--advertise-routes=192.168.1.0/24"
  ];
in
{
  sops.secrets.tailscale-auth-key = { };

  services.tailscale = {
    enable = true;
    openFirewall = true;
    useRoutingFeatures = "server";
    authKeyFile = config.sops.secrets.tailscale-auth-key.path;
    extraUpFlags = flags;
    extraSetFlags = flags;
  };
}
