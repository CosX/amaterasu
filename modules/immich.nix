{
  config,
  lib,
  pkgs,
  nixpkgs-immich,
  ...
}:
{
  assertions = [
    {
      assertion = lib.versionAtLeast config.services.immich.package.version "4.0.1";
      message = "immich ${config.services.immich.package.version} is older than the live DB schema (v4.0.1); Immich can't be downgraded";
    }
  ];

  services.immich = {
    enable = true;
    # Drop this line and the nixpkgs-immich input once nixos-unstable has 4.0.1 or newer.
    package = nixpkgs-immich.legacyPackages.${pkgs.stdenv.hostPlatform.system}.immich;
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
