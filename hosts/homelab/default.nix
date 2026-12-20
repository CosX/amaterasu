{ config, lib, ... }:
{
  imports = [
    ./hardware.nix
    ./disko.nix
    ./network.nix
    ../../modules/proxy.nix
    ../../modules/storage.nix
    ../../modules/postgres.nix
    ../../modules/gpu.nix
    ../../modules/adguard.nix
    ../../modules/cloudflared.nix
    ../../modules/web.nix
    ../../modules/homepage.nix
    ../../modules/monitoring.nix
    ../../modules/media.nix
    ../../modules/immich.nix
    ../../modules/home-assistant.nix
    ../../modules/unifi.nix
    ../../modules/syncthing.nix
    ../../modules/pgadmin.nix
  ];

  # Flip these during migration (phases 4-5 in the plan). While false, the
  # k8s cluster still owns the shared resource and this host stays out of the way.
  options.homelab.cutover = {
    dns = lib.mkEnableOption "taking over 192.168.1.66 (AdGuard DNS) from the Cilium LB";
    tunnel = lib.mkEnableOption "running the Cloudflare tunnel connector on this host";
    hardware = lib.mkEnableOption "GPU and Zigbee passthrough (enable once moved off the Talos VMs)";
  };

  config = {
    homelab.cutover = {
      dns = false;
      tunnel = false;
      hardware = false;
    };

    networking.hostName = "homelab";
    time.timeZone = "Europe/Oslo";
    i18n.defaultLocale = "en_US.UTF-8";

    nixpkgs.config.allowUnfree = true; # nvidia, unifi

    # The Proxmox host has ~30 GB usable, shared with the NAS, so this VM runs lean (7 GB while
    # Talos still runs, ~16 GB after). Compressed swap in RAM absorbs spikes from
    # immich-machine-learning and builds instead of the OOM killer.
    zramSwap = {
      enable = true;
      memoryPercent = 50;
    };

    nix.settings = {
      experimental-features = [ "nix-command" "flakes" ];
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

    # The repo's admin age key is copied to this path at install time
    # (nixos-anywhere --extra-files), so no re-encryption step is needed.
    sops = {
      defaultSopsFile = ../../secrets/homelab.yaml;
      age.keyFile = "/var/lib/sops-nix/key.txt";
    };

    # Pull-based GitOps, the Flux replacement: polls the public repo and switches.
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
