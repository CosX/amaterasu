{
  config,
  lib,
  pkgs,
  ...
}:
let
  ghcrLogin = {
    registry = "ghcr.io";
    username = "CosX";
    passwordFile = config.sops.secrets.ghcr-password.path;
  };

  blogImage = "ghcr.io/cosx/blog:45@sha256:7c10f3519e6eff09bf0881dccecb19e1df9cb0092858983a41b817b33d09aaa3";
  blogDigest = lib.last (lib.splitString "@" blogImage);
  blogReplicas = [
    {
      name = "blog";
      port = 8101;
    }
    {
      name = "blog-2";
      port = 8102;
    }
  ];
  podman = lib.getExe config.virtualisation.podman.package;
in
{
  sops.secrets.ghcr-password = { };
  sops.secrets.convertx-env = { };

  virtualisation.oci-containers.containers =
    lib.listToAttrs (
      map (
        { name, port }:
        lib.nameValuePair name {
          image = blogImage;
          login = ghcrLogin;
          ports = [ "127.0.0.1:${toString port}:80" ];
        }
      ) blogReplicas
    )
    // {
      convertx = {
        image = "ghcr.io/c4illin/convertx:v0.20.0@sha256:6259e0c1e063120b1ddbc6937372a83be58182b2c9dc82264f58e100907b3e51";
        ports = [ "127.0.0.1:8103:3000" ];
        environment.ACCOUNT_REGISTRATION = "false";
        environmentFiles = [ config.sops.secrets.convertx-env.path ];
        volumes = [ "/var/lib/convertx:/app/data" ];
      };
    };

  systemd.services =
    lib.listToAttrs (
      map (
        { name, ... }:
        lib.nameValuePair "podman-${name}" { restartIfChanged = false; }
      ) blogReplicas
    )
    // {
      blog-rollout = {
        description = "Replace the blog containers one at a time";
        wantedBy = [ "multi-user.target" ];
        after = map ({ name, ... }: "podman-${name}.service") blogReplicas;
        path = [ pkgs.curl ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          TimeoutStartSec = "10min";
        };
        script = ''
          roll() {
            name=$1
            port=$2
            running=$(${podman} inspect --format '{{.ImageName}}' "$name" || true)
            if [ "''${running##*@}" = "${blogDigest}" ]; then
              echo "$name already runs ${blogImage}"
              return
            fi
            echo "Replacing $name ($running)"
            systemctl restart "podman-$name.service"
            curl --silent --show-error --fail --output /dev/null \
              --max-time 5 --retry 60 --retry-delay 1 --retry-all-errors \
              "http://127.0.0.1:$port/"
            sleep 10
          }
        ''
        + lib.concatMapStrings ({ name, port }: ''
          roll ${name} ${toString port}
        '') blogReplicas;
      };
    };

  systemd.tmpfiles.rules = [ "d /var/lib/convertx 0750 root root -" ];

  homelab.vhosts = {
    blog = {
      upstream = lib.concatMapStringsSep " " (
        { port, ... }: "http://127.0.0.1:${toString port}"
      ) blogReplicas;
      extraConfig = ''
        lb_policy first
        lb_try_duration 10s
        health_uri /
        health_interval 5s
        health_timeout 3s
      '';
    };
    convertx.upstream = "http://127.0.0.1:8103";
    proxmox = {
      upstream = "https://192.168.1.2:8006";
      extraConfig = ''
        transport http {
          tls_insecure_skip_verify
        }
      '';
    };
  };
}
