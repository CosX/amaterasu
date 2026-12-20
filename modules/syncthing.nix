{ ... }:
{
  # Config (keys, devices, folders) is copied from the k8s config volume and stays
  # UI-managed. On k8s the folders lived on the container's own disk and were
  # re-synced from peers after every restart; point them at /srv/nas/syncthing in
  # the UI after the copy.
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
  # The module only creates configDir when it is under dataDir.
  systemd.tmpfiles.rules = [ "d /var/lib/syncthing 0700 syncthing syncthing -" ];
  systemd.services.syncthing.unitConfig.RequiresMountsFor = [ "/srv/nas/syncthing" ];
  systemd.services.syncthing.serviceConfig.BindPaths = [ "/srv/nas/syncthing:/data" ];

  homelab.vhosts.syncthing = {
    upstream = "http://127.0.0.1:8384";
    # syncthing rejects requests whose Host isn't localhost
    extraConfig = "header_up Host localhost";
  };
}
