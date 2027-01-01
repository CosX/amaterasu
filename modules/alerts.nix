{
  config,
  lib,
  pkgs,
  ...
}:
let
  ntfyPort = 2586;
  textfileDir = "/var/lib/node-exporter-textfile";

  alert = name: expr: duration: summary: {
    alert = name;
    inherit expr;
    for = duration;
    annotations.summary = summary;
  };
in
{
  services.ntfy-sh = {
    enable = true;
    settings = {
      base-url = "https://ntfy.solgard.solutions";
      listen-http = "127.0.0.1:${toString ntfyPort}";
      behind-proxy = true;
    };
  };
  homelab.vhosts.ntfy.upstream = "http://127.0.0.1:${toString ntfyPort}";

  services.prometheus = {
    exporters.node = {
      enabledCollectors = [ "textfile" ];
      extraFlags = [ "--collector.textfile.directory=${textfileDir}" ];
    };

    alertmanagers = [
      {
        static_configs = [
          { targets = [ "127.0.0.1:${toString config.services.prometheus.alertmanager.port}" ]; }
        ];
      }
    ];

    alertmanager = {
      enable = true;
      listenAddress = "127.0.0.1";
      extraFlags = [ "--cluster.listen-address=" ];
      configuration = {
        route = {
          receiver = "ntfy";
          group_by = [ "alertname" ];
          group_wait = "30s";
          group_interval = "5m";
          repeat_interval = "24h";
        };
        receivers = [
          {
            name = "ntfy";
            webhook_configs = [
              { url = "http://127.0.0.1:${toString ntfyPort}/homelab?template=alertmanager"; }
            ];
          }
        ];
      };
    };

    rules = [
      (builtins.toJSON {
        groups = [
          {
            name = "homelab";
            rules = [
              (alert "BackupFailed"
                ''node_systemd_unit_state{name="restic-backups-nas.service",state="failed"} == 1''
                "0m"
                "The restic backup failed"
              )
              (alert "BackupStale" "time() - restic_last_success_timestamp_seconds > 36 * 3600" "5m"
                "No successful restic backup in 36 hours"
              )
              (alert "BackupMetricMissing" "absent(restic_last_success_timestamp_seconds)" "1h"
                "restic has not reported a successful backup"
              )
              (alert "UnitFailed"
                ''node_systemd_unit_state{name!="restic-backups-nas.service",state="failed"} == 1''
                "5m"
                "{{ $labels.name }} failed"
              )
              (alert "SiteDown" "probe_success == 0" "5m" "{{ $labels.instance }} is down")
              (alert "TargetDown" "up == 0" "10m" "Prometheus cannot scrape {{ $labels.job }}")
              (alert "DiskFull"
                ''1 - node_filesystem_avail_bytes{mountpoint=~"/|/srv/nas/immich|/srv/backup/restic"} / node_filesystem_size_bytes > 0.85''
                "15m"
                "{{ $labels.mountpoint }} is {{ $value | humanizePercentage }} full"
              )
              (alert "CertExpiring" "probe_ssl_earliest_cert_expiry - time() < 14 * 86400" "1h"
                "The certificate for {{ $labels.instance }} expires in {{ $value | humanizeDuration }}"
              )
            ];
          }
        ];
      })
    ];
  };

  networking.hosts."192.168.1.10" = map (sub: "${sub}.solgard.solutions") (
    lib.remove "blog" (lib.attrNames config.homelab.vhosts)
  );

  systemd.tmpfiles.rules = [ "d ${textfileDir} 0755 root root -" ];

  systemd.services.restic-backups-nas.serviceConfig.ExecStartPost = lib.getExe (
    pkgs.writeShellApplication {
      name = "restic-report-success";
      runtimeInputs = [ pkgs.coreutils ];
      text = ''
        tmp=$(mktemp ${textfileDir}/restic.XXXXXX)
        echo "restic_last_success_timestamp_seconds $(date +%s)" > "$tmp"
        chmod 644 "$tmp"
        mv "$tmp" ${textfileDir}/restic.prom
      '';
    }
  );
}
