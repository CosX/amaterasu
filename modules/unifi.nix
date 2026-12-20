{ pkgs, ... }:
{
  # Bundled MongoDB, no auth. Restore state from an autobackup (.unf) via the
  # setup wizard rather than copying the old mongo volume.
  services.unifi = {
    enable = true;
    unifiPackage = pkgs.unifi;
    mongodbPackage = pkgs.mongodb-7_0;
    openFirewall = false; # needed ports are opened in network.nix
  };
  # Controller serves its own self-signed cert on 8443.
  homelab.vhosts.unifi = {
    upstream = "https://127.0.0.1:8443";
    extraConfig = ''
      transport http {
        tls_insecure_skip_verify
      }
    '';
  };
}
