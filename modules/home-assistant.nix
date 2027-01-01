{
  config,
  lib,
  pkgs,
  ...
}:
let
  zigbee = "/dev/serial/by-id/usb-ITEAD_SONOFF_Zigbee_3.0_USB_Dongle_Plus_V2_20231101083603-if00";
  cards = pkgs.home-assistant-custom-lovelace-modules;
  clockWeatherCard = cards.clock-weather-card.overrideAttrs {
    installPhase = ''
      runHook preInstall
      cp -r dist $out
      runHook postInstall
    '';
  };
in
{
  virtualisation.oci-containers.containers.home-assistant = {
    image = "ghcr.io/home-assistant/home-assistant:2026.12.4@sha256:c3df3045f5b54ba0d889fe0f584284fb0c0feb249e2cfd93c1908e831d6cbfea";
    environment.TZ = "Europe/Oslo";
    volumes = [
      "/var/lib/home-assistant:/config"
      "/run/dbus:/run/dbus:ro"
      "${cards.bubble-card}:/config/www/community/Bubble-Card:ro"
      "${clockWeatherCard}:/config/www/community/clock-weather-card:ro"
    ];
    extraOptions = [
      "--network=host"
      "--privileged"
    ]
    ++ lib.optional config.homelab.cutover.hardware "--device=${zigbee}:/dev/ttyACM0";
  };
  systemd.tmpfiles.rules = [ "d /var/lib/home-assistant 0750 root root -" ];
  hardware.bluetooth.enable = true;

  homelab.vhosts.home.upstream = "http://127.0.0.1:8123";
}
