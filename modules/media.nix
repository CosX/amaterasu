{ config, lib, ... }:
{
  services.jellyfin = {
    enable = true;
    user = "media";
    group = "media";
  }
  // lib.optionalAttrs config.homelab.cutover.hardware {
    hardwareAcceleration = {
      enable = true;
      type = "nvenc";
      device = "/dev/nvidia0";
    };
  };
  users.users.media.extraGroups = [
    "video"
    "render"
  ];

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
  services.bazarr = {
    enable = true;
    user = "media";
    group = "media";
  };
  services.prowlarr.enable = true;
  services.seerr.enable = true;

  sops.secrets.gluetun-env = { };
  virtualisation.oci-containers.containers = {
    gluetun = {
      image = "docker.io/qmcgaw/gluetun:v3.41.4@sha256:b395fc6795b153dbbbee49e30a44b3684dc111e924d4ccdf0b48d9c42a40a3f6";
      environment = {
        VPN_SERVICE_PROVIDER = "protonvpn";
        SERVER_COUNTRIES = "Germany";
        VPN_PORT_FORWARDING = "on";
        PORT_FORWARD_ONLY = "on";
        FIREWALL_INPUT_PORTS = "8090,8191";
        FIREWALL_OUTBOUND_SUBNETS = "10.88.0.0/16";
        TZ = "Europe/Oslo";
      };
      environmentFiles = [ config.sops.secrets.gluetun-env.path ];
      volumes = [ "/var/lib/gluetun:/gluetun" ];
      ports = [
        "127.0.0.1:8090:8090"
        "127.0.0.1:8191:8191"
      ];
      capabilities.NET_ADMIN = true;
      devices = [ "/dev/net/tun:/dev/net/tun" ];
    };
    qbittorrent = {
      image = "docker.io/linuxserver/qbittorrent:5.3.1@sha256:af8cc154ff9011302b023e3e9b62366e6c5abaadacb9cbb18b8c346a2802835e";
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
      image = "docker.io/flaresolverr/flaresolverr:v3.5.2@sha256:c80ae007ce2ccdcd217a12426e4f039ef763ff90738c808d38810c3e59323767";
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
    bazarr.upstream = "http://127.0.0.1:${toString config.services.bazarr.settings.general.port}";
    prowlarr.upstream = "http://127.0.0.1:9696";
    qbittorrent.upstream = "http://127.0.0.1:8090";
  };
}
