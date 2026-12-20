{ ... }:
{
  # Config (keys, devices, folders) is copied from the k8s config volume and stays
  # UI-managed; folder paths inside it pointed at /data, hence the bind mount below.
  services.syncthing = {
    enable = true;
    dataDir = "/srv/nas/syncthing";
    configDir = "/var/lib/syncthing";
    guiAddress = "127.0.0.1:8384";
    overrideDevices = false;
    overrideFolders = false;
    settings.options.urAccepted = -1;
    settings.options.natEnabled = false;
  };
  systemd.services.syncthing.unitConfig.RequiresMountsFor = [ "/srv/nas/syncthing" ];
  systemd.services.syncthing.serviceConfig.BindPaths = [ "/srv/nas/syncthing:/data" ];

  homelab.vhosts.syncthing = {
    upstream = "http://127.0.0.1:8384";
    # syncthing rejects requests whose Host isn't localhost
    extraConfig = "header_up Host localhost";
  };
}
