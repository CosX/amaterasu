{ config, lib, ... }:
let
  domain = "solgard.solutions";
  cfg = config.homelab.vhosts;
in
{
  # Replaces cert-manager + Cilium ingress. Each service module adds
  #   homelab.vhosts.<subdomain>.upstream = "http://127.0.0.1:<port>";
  # and gets <subdomain>.solgard.solutions behind the wildcard cert.
  options.homelab.vhosts = lib.mkOption {
    default = { };
    type = lib.types.attrsOf (lib.types.submodule {
      options = {
        upstream = lib.mkOption { type = lib.types.str; };
        extraConfig = lib.mkOption {
          type = lib.types.lines;
          default = "";
          description = "Extra Caddy directives inside the reverse_proxy block.";
        };
      };
    });
  };

  config = {
    sops.secrets.cloudflare-dns-env = { };

    security.acme = {
      acceptTerms = true;
      defaults.email = "karl@solgard.solutions";
      certs.${domain} = {
        domain = "*.${domain}";
        extraDomainNames = [ domain ];
        dnsProvider = "cloudflare";
        environmentFile = config.sops.secrets.cloudflare-dns-env.path;
        group = config.services.caddy.group;
      };
    };

    services.caddy = {
      enable = true;
      virtualHosts = lib.mapAttrs' (sub: v:
        lib.nameValuePair "${sub}.${domain}" {
          useACMEHost = domain;
          extraConfig = ''
            reverse_proxy ${v.upstream} {
              ${v.extraConfig}
            }
          '';
        }) cfg;
    };
  };
}
