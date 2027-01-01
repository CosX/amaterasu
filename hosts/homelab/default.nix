{ config, lib, ... }:
{
  imports = [
    ./hardware.nix
    ./disko.nix
    ./network.nix
    ../../modules/proxy.nix
    ../../modules/storage.nix
    ../../modules/postgres.nix
    ../../modules/backup.nix
    ../../modules/gpu.nix
    ../../modules/adguard.nix
    ../../modules/cloudflared.nix
    ../../modules/web.nix
    ../../modules/homepage.nix
    ../../modules/monitoring.nix
    ../../modules/alerts.nix
    ../../modules/media.nix
    ../../modules/immich.nix
    ../../modules/home-assistant.nix
    ../../modules/arcade.nix
    ../../modules/romm.nix
    ../../modules/unifi.nix
    ../../modules/syncthing.nix
    ../../modules/pgadmin.nix
    ../../modules/tailscale.nix
    ../../modules/patching.nix
  ];

  options.homelab.cutover = {
    dns = lib.mkEnableOption "taking over 192.168.1.66 (AdGuard DNS) from the Cilium LB";
    tunnel = lib.mkEnableOption "running the Cloudflare tunnel connector on this host";
    hardware = lib.mkEnableOption "GPU and Zigbee passthrough (enable once moved off the Talos VMs)";
  };

  config = {
    homelab.cutover = {
      dns = true;
      tunnel = true;
      hardware = true;
    };

    networking.hostName = "homelab";
    time.timeZone = "Europe/Oslo";
    i18n.defaultLocale = "en_US.UTF-8";

    nixpkgs.config.allowUnfree = true;

    zramSwap = {
      enable = true;
      memoryPercent = 50;
    };

    nix.settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      trusted-users = [ "root" ];
    };
    nix.gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };

    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        PermitRootLogin = "prohibit-password";
      };
    };
    users.users.root.openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDMTejFrW+GqcMz2pf1132UFbDvosfh726YKsNhOwJcy karl@solgard.solutions"
    ];

    sops = {
      defaultSopsFile = ../../secrets/homelab.yaml;
      age.keyFile = "/var/lib/sops-nix/key.txt";
    };

    services.comin = {
      enable = true;
      remotes = [
        {
          name = "origin";
          url = "https://github.com/CosX/amaterasu.git";
          branches.main.name = "main";
        }
      ];
    };

    virtualisation.podman.enable = true;
    virtualisation.oci-containers.backend = "podman";

    system.stateVersion = "26.05";
  };
}
