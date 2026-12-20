{ config, lib, ... }:
let
  zigbee = "/dev/serial/by-id/usb-ITEAD_SONOFF_Zigbee_3.0_USB_Dongle_Plus_V2_20231101083603-if00";
in
{
  # Container rather than services.home-assistant: the config relies on HACS and
  # UI-installed custom components (bambu_lab, plejd) that the Nix module can't manage.
  virtualisation.oci-containers.containers.home-assistant = {
    image = "ghcr.io/home-assistant/home-assistant:stable";
    environment.TZ = "Europe/Oslo";
    volumes = [
      "/var/lib/home-assistant:/config"
      "/run/dbus:/run/dbus:ro" # bluetooth (plejd)
    ];
    extraOptions = [ "--network=host" "--privileged" ]
      # ZHA's config entry (copied from k8s) opens /dev/ttyACM0 inside the container.
      ++ lib.optional config.homelab.cutover.hardware "--device=${zigbee}:/dev/ttyACM0";
  };
  systemd.tmpfiles.rules = [ "d /var/lib/home-assistant 0750 root root -" ];
  hardware.bluetooth.enable = true;

  # configuration.yaml must trust Caddy: http.trusted_proxies = [ 127.0.0.1 ].
  homelab.vhosts.home.upstream = "http://127.0.0.1:8123";
}
