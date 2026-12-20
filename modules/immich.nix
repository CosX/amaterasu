{ config, lib, ... }:
{
  # The k8s deployment already migrated the DB schema to v3.4.2; restoring that dump
  # into an older immich fails. Bump this when k8s moves before cutover.
  assertions = [{
    assertion = lib.versionAtLeast config.services.immich.package.version "3.4.2";
    message = "immich ${config.services.immich.package.version} is older than the k8s DB schema (v3.4.2); update nixpkgs";
  }];

  # Uses the local postgres (module creates the DB + vectorchord) and its own redis.
  # The k8s pod saw the library at /data; immich rewrites stored paths itself on
  # first start when IMMICH_MEDIA_LOCATION changes ("media location migration").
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
