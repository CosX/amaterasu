{ ... }:
{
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
  systemd.tmpfiles.rules = [ "d /var/lib/syncthing 0700 syncthing syncthing -" ];
  systemd.services.syncthing.unitConfig.RequiresMountsFor = [ "/srv/nas/syncthing" ];
  systemd.services.syncthing.serviceConfig.BindPaths = [ "/srv/nas/syncthing:/data" ];

  homelab.vhosts.syncthing = {
    upstream = "http://127.0.0.1:8384";
    extraConfig = "header_up Host localhost";
  };
}
