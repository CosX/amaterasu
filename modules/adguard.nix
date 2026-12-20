{ config, lib, ... }:
{
  # Config (AdGuardHome.yaml + data/) is copied from the k8s adguard-pvc into
  # /var/lib/AdGuardHome and stays UI-editable; only the web listener is pinned
  # here so it doesn't fight Caddy for :80.
  services.adguardhome = {
    enable = true;
    mutableSettings = true;
    settings.http.address = "127.0.0.1:3000";
  };
  homelab.vhosts.adguard.upstream = "http://127.0.0.1:3000";

  # Pushes config to the secondary AdGuard on the Pi (192.168.1.58). Only after the
  # DNS cutover: until then k8s AdGuard is the origin and has its own sync, and running
  # this too made the Pi flip between the two configs every 5 minutes.
  sops.secrets.adguard-sync-env = { };
  environment.etc."adguardhome-sync.yaml".text = ''
    cron: "*/5 * * * *"
    # Its web API defaults to :8080, which UniFi needs for device inform (both use
    # the host network). Not opened in the firewall.
    api:
      port: 8089
    runOnStart: true
    origin:
      url: "http://127.0.0.1:3000"
    replicas:
      - url: "http://192.168.1.58"
  '';
  virtualisation.oci-containers.containers.adguardhome-sync = lib.mkIf config.homelab.cutover.dns {
    image = "ghcr.io/bakito/adguardhome-sync:latest";
    cmd = [ "run" "--config" "/config/adguardhome-sync.yaml" "--replica-auto-setup" ];
    environmentFiles = [ config.sops.secrets.adguard-sync-env.path ];
    volumes = [ "/etc/adguardhome-sync.yaml:/config/adguardhome-sync.yaml:ro" ];
    extraOptions = [ "--network=host" ];
  };
}
