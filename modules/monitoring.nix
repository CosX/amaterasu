{
  config,
  lib,
  pkgs,
  ...
}:
let
  exporters = config.services.prometheus.exporters;

  blackboxConfig = (pkgs.formats.yaml { }).generate "blackbox.yml" {
    modules.http_2xx = {
      prober = "http";
      timeout = "10s";
      http = {
        method = "GET";
        preferred_ip_protocol = "ip4";
        valid_status_codes = [
          200
          204
          401
          403
        ];
      };
    };
  };

  local = port: "127.0.0.1:${toString port}";

  job = name: port: {
    job_name = name;
    static_configs = [ { targets = [ (local port) ]; } ];
  };

  arrs = {
    sonarr = {
      port = 8989;
      config = "/var/lib/sonarr/config.xml";
      exporterPort = 9708;
    };
    radarr = {
      port = 7878;
      config = "/var/lib/radarr/config.xml";
      exporterPort = 9709;
    };
    prowlarr = {
      port = 9696;
      config = "/var/lib/prowlarr/config.xml";
      exporterPort = 9710;
    };
  };

  dashboards = pkgs.writeTextDir "homelab.json" (
    builtins.toJSON (import ./dashboards/homelab.nix { inherit lib; })
  );
in
{
  services.caddy.globalConfig = ''
    metrics {
      per_host
    }
  '';

  services.prometheus = {
    enable = true;
    listenAddress = "127.0.0.1";
    retentionTime = "90d";
    extraFlags = [ "--storage.tsdb.retention.size=12GB" ];

    exporters = {
      node = {
        enable = true;
        listenAddress = "127.0.0.1";
        enabledCollectors = [ "systemd" ];
      };
      blackbox = {
        enable = true;
        listenAddress = "127.0.0.1";
        configFile = blackboxConfig;
      };
      nvidia-gpu = {
        enable = true;
        listenAddress = "127.0.0.1";
      };
      podman = {
        enable = true;
        listenAddress = "127.0.0.1";
      };
      postgres = {
        enable = true;
        listenAddress = "127.0.0.1";
        runAsLocalSuperUser = true;
      };
    }
    // lib.mapAttrs' (
      name: a:
      lib.nameValuePair "exportarr-${name}" {
        enable = true;
        listenAddress = "127.0.0.1";
        port = a.exporterPort;
        url = "http://127.0.0.1:${toString a.port}";
        environment.CONFIG = "%d/config";
      }
    ) arrs;

    scrapeConfigs = [
      (job "prometheus" config.services.prometheus.port)
      (job "node" exporters.node.port)
      (job "gpu" exporters.nvidia-gpu.port)
      (job "podman" exporters.podman.port)
      (job "postgres" exporters.postgres.port)
      (job "caddy" 2019)
      {
        job_name = "blackbox";
        scrape_interval = "1m";
        metrics_path = "/probe";
        params.module = [ "http_2xx" ];
        static_configs = [
          { targets = map (sub: "https://${sub}.solgard.solutions") (lib.attrNames config.homelab.vhosts); }
        ];
        relabel_configs = [
          {
            source_labels = [ "__address__" ];
            target_label = "__param_target";
          }
          {
            source_labels = [ "__param_target" ];
            target_label = "instance";
          }
          {
            target_label = "__address__";
            replacement = local exporters.blackbox.port;
          }
        ];
      }
    ]
    ++ lib.mapAttrsToList (name: a: job name a.exporterPort) arrs;
  };

  systemd.services = lib.mapAttrs' (
    name: a:
    lib.nameValuePair "prometheus-exportarr-${name}-exporter" {
      after = [ "${name}.service" ];
      serviceConfig.LoadCredential = [ "config:${a.config}" ];
    }
  ) arrs;

  sops.secrets.grafana-admin-password.owner = "grafana";
  sops.secrets.grafana-secret-key.owner = "grafana";
  services.grafana = {
    enable = true;
    settings = {
      server = {
        http_addr = "127.0.0.1";
        http_port = 3001;
        domain = "grafana.solgard.solutions";
        root_url = "https://grafana.solgard.solutions";
      };
      security = {
        admin_user = "admin";
        admin_password = "$__file{${config.sops.secrets.grafana-admin-password.path}}";
        secret_key = "$__file{${config.sops.secrets.grafana-secret-key.path}}";
      };
    };
    provision = {
      datasources.settings.datasources = [
        {
          name = "Prometheus";
          uid = "prometheus";
          type = "prometheus";
          url = "http://${local config.services.prometheus.port}";
          isDefault = true;
        }
      ];
      dashboards.settings.providers = [
        {
          name = "homelab";
          options.path = dashboards;
        }
      ];
    };
  };
  homelab.vhosts.grafana.upstream = "http://127.0.0.1:3001";
  homelab.vhosts.prometheus.upstream = "http://${local config.services.prometheus.port}";
}
