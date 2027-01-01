{ config, lib, ... }:
let
  primaryIp = "192.168.1.10";
  dnsIp = "192.168.1.66";
in
{
  networking.useNetworkd = true;
  networking.useDHCP = false;
  services.resolved.enable = false;
  networking.nameservers = [
    "1.1.1.1"
    "192.168.1.58"
  ];

  systemd.network.networks."10-lan" = {
    matchConfig.Name = "en*";
    address = [ "${primaryIp}/24" ] ++ lib.optional config.homelab.cutover.dns "${dnsIp}/24";
    routes = [ { Gateway = "192.168.1.1"; } ];
    linkConfig.RequiredForOnline = "routable";
  };

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [
      22
      80
      443
      53
      8080
      22000
    ];
    allowedUDPPorts = [
      53
      3478
      10001
      22000
      21027
    ];
  };
}
