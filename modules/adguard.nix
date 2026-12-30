{ config, lib, ... }:
{
  services.adguardhome = {
    enable = true;
    mutableSettings = true;
    settings.http.address = "127.0.0.1:3000";
  };
  homelab.vhosts.adguard.upstream = "http://127.0.0.1:3000";

  sops.secrets.adguard-sync-env = { };
  environment.etc."adguardhome-sync.yaml".text = ''
    cron: "*/5 * * * *"
    api:
      port: 8089
    runOnStart: true
    origin:
      url: "http://127.0.0.1:3000"
    replicas:
      - url: "http://192.168.1.58"
  '';
  virtualisation.oci-containers.containers.adguardhome-sync = lib.mkIf config.homelab.cutover.dns {
    image = "ghcr.io/bakito/adguardhome-sync:v0.10.3@sha256:7a4c1d65b513089767adffa44d9f2bc98ebcd33c2d9518510fe21d72b7d1b9ab";
    cmd = [ "run" "--config" "/config/adguardhome-sync.yaml" "--replica-auto-setup" ];
    environmentFiles = [ config.sops.secrets.adguard-sync-env.path ];
    volumes = [ "/etc/adguardhome-sync.yaml:/config/adguardhome-sync.yaml:ro" ];
    extraOptions = [ "--network=host" ];
  };
}
