{ ... }:
let
  link = name: sub: icon: description: {
    ${name} = {
      href = "https://${sub}.solgard.solutions";
      inherit icon description;
    };
  };
in
{
  services.homepage-dashboard = {
    enable = true;
    listenPort = 8082;
    allowedHosts = "homepage.solgard.solutions";
    settings = {
      title = "Solgard Homelab";
      favicon = "https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/nixos.png";
      headerStyle = "clean";
      layout = [
        { "Smart Home".icon = "mdi-home-automation"; }
        { Media.icon = "mdi-filmstrip"; }
        { "Media Management".icon = "mdi-download-circle"; }
        { Infrastructure.icon = "mdi-server"; }
        { Monitoring.icon = "mdi-chart-line"; }
        { Tools.icon = "mdi-toolbox"; }
      ];
    };
    services = [
      {
        "Smart Home" = [
          (link "Home Assistant" "home" "home-assistant" "Home automation")
          (link "AdGuard Home" "adguard" "adguard-home" "DNS ad blocker")
        ];
      }
      {
        Media = [
          (link "Jellyfin" "jellyfin" "jellyfin" "Media server")
          (link "Jellyseerr" "jellyseerr" "jellyseerr" "Media requests")
          (link "RomM" "romm" "romm" "Game library")
        ];
      }
      {
        "Media Management" = [
          (link "Radarr" "radarr" "radarr" "Movie management")
          (link "Sonarr" "sonarr" "sonarr" "TV show management")
          (link "Bazarr" "bazarr" "bazarr" "Subtitle management")
          (link "Prowlarr" "prowlarr" "prowlarr" "Indexer management")
          (link "qBittorrent" "qbittorrent" "qbittorrent" "Torrent client")
        ];
      }
      {
        Infrastructure = [
          (link "Unifi" "unifi" "unifi" "Network management")
          (link "Proxmox" "proxmox" "proxmox" "Hypervisor")
          (link "Syncthing" "syncthing" "syncthing" "File synchronization")
        ];
      }
      {
        Monitoring = [
          (link "Grafana" "grafana" "grafana" "Dashboards & metrics")
          (link "ntfy" "ntfy" "ntfy" "Alerts")
        ];
      }
      {
        Tools = [
          (link "Immich" "immich" "immich" "Photo management")
          (link "ConvertX" "convertx" "convertx" "File converter")
          (link "pgAdmin" "pgadmin" "postgresql" "Database admin")
          (link "Blog" "blog" "ghost" "Blog")
        ];
      }
    ];
  };
  homelab.vhosts.homepage.upstream = "http://127.0.0.1:8082";
}
