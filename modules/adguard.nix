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
    image = "ghcr.io/bakito/adguardhome-sync:v0.10.4@sha256:9d75a47a977f45f19602ceb6a0c739541100d4c9d33b2663f8b0609a84b21d73";
    cmd = [
      "run"
      "--config"
      "/config/adguardhome-sync.yaml"
      "--replica-auto-setup"
    ];
    environmentFiles = [ config.sops.secrets.adguard-sync-env.path ];
    volumes = [ "/etc/adguardhome-sync.yaml:/config/adguardhome-sync.yaml:ro" ];
    extraOptions = [ "--network=host" ];
  };
}
