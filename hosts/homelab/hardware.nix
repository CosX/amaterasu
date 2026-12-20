{ modulesPath, ... }:
{
  # Proxmox VM: q35 + OVMF (UEFI is required for GPU passthrough), virtio-scsi disk, cpu=host.
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.initrd.availableKernelModules = [ "ahci" "xhci_pci" "virtio_pci" "virtio_scsi" "sd_mod" "sr_mod" ];
  # Zigbee dongle (Sonoff, CP210x / CDC-ACM)
  boot.kernelModules = [ "cdc_acm" "cp210x" ];

  services.qemuGuest.enable = true;

  nixpkgs.hostPlatform = "x86_64-linux";
  hardware.cpu.amd.updateMicrocode = true;
}
