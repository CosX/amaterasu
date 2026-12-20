{ config, lib, ... }:
{
  # Jellyfin + *arr run as the `media` user (uid 1057 / gid 1056) so they keep
  # read/write on the NAS files the linuxserver containers created.
  # Library paths (/tv, /movies, /data/*, /downloads) are bind-mounted in storage.nix.

  services.jellyfin = {
    enable = true;
    user = "media";
    group = "media";
  } // lib.optionalAttrs config.homelab.cutover.hardware {
    hardwareAcceleration = {
      enable = true;
      type = "nvenc";
      device = "/dev/nvidia0";
    };
  };
  users.users.media.extraGroups = [ "video" "render" ];

  services.sonarr = {
    enable = true;
    user = "media";
    group = "media";
    dataDir = "/var/lib/sonarr";
  };
  services.radarr = {
    enable = true;
    user = "media";
    group = "media";
    dataDir = "/var/lib/radarr";
  };
  services.prowlarr.enable = true;
  services.seerr.enable = true; # formerly Jellyseerr

  # qBittorrent and FlareSolverr share gluetun's network namespace, so all their
  # traffic goes through ProtonVPN. Ports are published on the gluetun container.
  sops.secrets.gluetun-env = { };
  virtualisation.oci-containers.containers = {
    gluetun = {
      image = "docker.io/qmcgaw/gluetun:v3.41.3";
      environment = {
        VPN_SERVICE_PROVIDER = "protonvpn";
        SERVER_COUNTRIES = "Germany";
        VPN_PORT_FORWARDING = "on";
        PORT_FORWARD_ONLY = "on";
        FIREWALL_INPUT_PORTS = "8090,8191";
        # podman default bridge, so the host can reach the published ports
        FIREWALL_OUTBOUND_SUBNETS = "10.88.0.0/16";
        TZ = "Europe/Oslo";
      };
      environmentFiles = [ config.sops.secrets.gluetun-env.path ];
      volumes = [ "/var/lib/gluetun:/gluetun" ];
      ports = [
        # qbittorrent web UI. Not 8080: that belongs to unifi on the host, and qBittorrent
        # rejects a Host header whose port differs from its own, so both sides use 8090.
        "127.0.0.1:8090:8090"
        "127.0.0.1:8191:8191" # flaresolverr
      ];
      capabilities.NET_ADMIN = true;
      devices = [ "/dev/net/tun:/dev/net/tun" ];
    };
    qbittorrent = {
      image = "docker.io/linuxserver/qbittorrent:latest";
      dependsOn = [ "gluetun" ];
      environment = {
        PUID = "1057";
        PGID = "1056";
        TZ = "Europe/Oslo";
        WEBUI_PORT = "8090";
      };
      volumes = [
        "/var/lib/qbittorrent:/config"
        "/srv/nas/downloads/movies:/downloads/movies"
        "/srv/nas/downloads/tv:/downloads/tv"
      ];
      extraOptions = [ "--network=container:gluetun" ];
    };
    flaresolverr = {
      image = "ghcr.io/flaresolverr/flaresolverr:latest";
      dependsOn = [ "gluetun" ];
      environment = {
        LOG_LEVEL = "info";
        LOG_HTML = "false";
        CAPTCHA_SOLVER = "none";
        TZ = "Europe/Oslo";
      };
      extraOptions = [ "--network=container:gluetun" ];
    };
  };
  systemd.tmpfiles.rules = [
    "d /var/lib/gluetun 0700 root root -"
    "d /var/lib/qbittorrent 0750 media media -"
  ];
  systemd.services.podman-qbittorrent = {
    unitConfig.RequiresMountsFor = [ "/srv/nas/downloads" ];
    # dependsOn only waits for the gluetun container to start. If qBittorrent comes up
    # before the tunnel and its DNS work, its tracker announces time out and stay broken
    # until a restart, so wait for gluetun's health endpoint first.
    preStart = ''
      until ${config.virtualisation.podman.package}/bin/podman exec gluetun \
          wget -q -T 3 -O /dev/null http://127.0.0.1:9999; do
        sleep 3
      done
    '';
    serviceConfig.TimeoutStartSec = lib.mkForce 300;
  };

  homelab.vhosts = {
    jellyfin.upstream = "http://127.0.0.1:8096";
    jellyseerr.upstream = "http://127.0.0.1:${toString config.services.seerr.port}";
    sonarr.upstream = "http://127.0.0.1:8989";
    radarr.upstream = "http://127.0.0.1:7878";
    prowlarr.upstream = "http://127.0.0.1:9696";
    qbittorrent.upstream = "http://127.0.0.1:8090";
  };
}
