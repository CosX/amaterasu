{ config, lib, ... }:
{
  assertions = [{
    assertion = lib.versionAtLeast config.services.immich.package.version "3.4.2";
    message = "immich ${config.services.immich.package.version} is older than the k8s DB schema (v3.4.2); update nixpkgs";
  }];

  services.immich = {
    enable = true;
    host = "127.0.0.1";
    port = 2283;
    mediaLocation = "/srv/nas/immich";
    environment = {
      TZ = "Europe/Oslo";
      UV_USE_IO_URING = "0";
    };
  };
  systemd.services.immich-server.unitConfig.RequiresMountsFor = [ "/srv/nas/immich" ];

  homelab.vhosts.immich.upstream = "http://127.0.0.1:2283";
}
