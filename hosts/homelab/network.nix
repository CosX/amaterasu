{ config, lib, ... }:
let
  # Outside the Cilium LB range (.60-.99). Reserve/exclude it on the BE800 before install.
  primaryIp = "192.168.1.10";
  dnsIp = "192.168.1.66";
in
{
  networking.useNetworkd = true;
  networking.useDHCP = false;
  # AdGuard binds :53 itself; the resolved stub would collide with it.
  services.resolved.enable = false;
  networking.nameservers = [ "1.1.1.1" "192.168.1.58" ];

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
      8080 # unifi device inform
      22000 # syncthing
    ];
    allowedUDPPorts = [
      53
      3478 # unifi STUN
      10001 # unifi discovery
      22000 # syncthing QUIC
      21027 # syncthing discovery
    ];
  };
}
