{ config, lib, ... }:
lib.mkIf config.homelab.cutover.hardware {
  # NVIDIA card passed through from Proxmox (was on talos-a59-40s).
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.graphics.enable = true;
  hardware.nvidia = {
    # Talos used the proprietary (nonfree) kmod; keep that, it works on pre-Turing cards too.
    open = false;
    modesetting.enable = true;
    nvidiaSettings = false;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
  };
  # For containers that want the GPU (immich-machine-learning if ever needed).
  hardware.nvidia-container-toolkit.enable = true;
}
