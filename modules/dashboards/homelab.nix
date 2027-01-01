{ lib }:
let
  ds = {
    type = "prometheus";
    uid = "prometheus";
  };

  pos = x: y: w: h: {
    inherit
      x
      y
      w
      h
      ;
  };

  target = expr: legend: {
    datasource = ds;
    inherit expr;
    legendFormat = legend;
    refId = legend;
  };

  thresholds = steps: {
    mode = "absolute";
    steps = [
      {
        color = "green";
        value = null;
      }
    ]
    ++ steps;
  };

  warnAt =
    warn: crit:
    thresholds [
      {
        color = "orange";
        value = warn;
      }
      {
        color = "red";
        value = crit;
      }
    ];

  upDown = [
    {
      type = "value";
      options = {
        "0" = {
          text = "down";
          color = "red";
        };
        "1" = {
          text = "up";
          color = "green";
        };
      };
    }
  ];

  row = title: y: {
    type = "row";
    inherit title;
    collapsed = false;
    gridPos = pos 0 y 24 1;
    panels = [ ];
  };

  stat = title: gridPos: unit: th: expr: {
    type = "stat";
    inherit title gridPos;
    datasource = ds;
    targets = [ (target expr "A") ];
    fieldConfig.defaults = {
      inherit unit;
      decimals = if unit == "s" then 0 else null;
      thresholds = th;
      color.mode = "thresholds";
    };
    options = {
      reduceOptions = {
        calcs = [ "lastNotNull" ];
        fields = "";
        values = false;
      };
      colorMode = "background";
      graphMode = "area";
      textMode = "value";
    };
  };

  timeseries = title: gridPos: unit: targets: {
    type = "timeseries";
    inherit title gridPos targets;
    datasource = ds;
    fieldConfig.defaults = {
      inherit unit;
      custom = {
        fillOpacity = 15;
        lineWidth = 1;
        showPoints = "never";
      };
    };
    options = {
      legend = {
        displayMode = "table";
        placement = "right";
        calcs = [
          "lastNotNull"
          "max"
        ];
      };
      tooltip = {
        mode = "multi";
        sort = "desc";
      };
    };
  };

  stacked = p: lib.recursiveUpdate p { fieldConfig.defaults.custom.stacking.mode = "normal"; };

  statusTimeline = title: gridPos: expr: legend: {
    type = "state-timeline";
    inherit title gridPos;
    datasource = ds;
    targets = [ (target expr legend) ];
    fieldConfig.defaults = {
      mappings = upDown;
      thresholds = thresholds [ ];
      color.mode = "thresholds";
    };
    options = {
      showValue = "never";
      mergeValues = true;
      rowHeight = 0.8;
      legend.showLegend = false;
    };
  };

  bargauge = title: gridPos: expr: legend: {
    type = "bargauge";
    inherit title gridPos;
    datasource = ds;
    targets = [ (target expr legend) ];
    fieldConfig.defaults = {
      unit = "percentunit";
      min = 0;
      max = 1;
      thresholds = warnAt 0.8 0.9;
      color.mode = "thresholds";
    };
    options = {
      displayMode = "gradient";
      orientation = "horizontal";
      reduceOptions = {
        calcs = [ "lastNotNull" ];
        fields = "";
        values = false;
      };
    };
  };

  services = lib.concatStringsSep "|" [
    "podman-.*"
    "jellyfin"
    "sonarr"
    "radarr"
    "bazarr"
    "prowlarr"
    "seerr"
    "immich-.*"
    "redis-immich"
    "postgresql"
    "caddy"
    "adguardhome"
    "cloudflared-tunnel-.*"
    "syncthing"
    "homepage-dashboard"
    "pgadmin"
    "grafana"
    "prometheus"
    "comin"
  ];

  rate = metric: "rate(${metric}[$__rate_interval])";

  container = expr: "${expr} * on(id) group_left(name) podman_container_info";

  panels = [
    (row "Overview" 0)
    (stat "Uptime" (pos 0 1 3 4) "s" (thresholds [ ]) "time() - node_boot_time_seconds")
    (stat "CPU" (pos 3 1 3
      4
    ) "percentunit" (warnAt 0.7 0.9) "1 - avg(${rate ''node_cpu_seconds_total{mode="idle"}''})")
    (stat "Memory" (pos 6 1 3
      4
    ) "percentunit" (warnAt 0.8 0.9) "1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes")
    (stat "Swap (zram)" (pos 9 1 3
      4
    ) "bytes" (warnAt 1000000000 4000000000) "node_memory_SwapTotal_bytes - node_memory_SwapFree_bytes")
    (stat "Root disk" (pos 12 1 3 4) "percentunit" (warnAt 0.8 0.9)
      ''1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"}''
    )
    (stat "NAS" (pos 15 1 3 4) "percentunit" (warnAt 0.8 0.9)
      ''1 - node_filesystem_avail_bytes{mountpoint="/srv/nas/videos"} / node_filesystem_size_bytes{mountpoint="/srv/nas/videos"}''
    )
    (stat "Failed units" (pos 18 1 3 4) "none" (thresholds [
      {
        color = "red";
        value = 1;
      }
    ]) ''count(node_systemd_unit_state{state="failed"} == 1) or vector(0)'')
    (stat "Sites down" (pos 21 1 3 4) "none" (thresholds [
      {
        color = "red";
        value = 1;
      }
    ]) "count(probe_success == 0) or vector(0)")

    (row "Services" 5)
    (statusTimeline "Websites" (pos 0 6 8 14) "probe_success" "{{instance}}")
    (statusTimeline "Systemd units" (pos 8 6 10
      14
    ) ''node_systemd_unit_state{state="active", name=~"(${services})\\.service"}'' "{{name}}")
    (statusTimeline "Scrape targets" (pos 18 6 6 14) "up" "{{job}}")

    (row "Host" 20)
    (stacked (
      timeseries "CPU by mode" (pos 0 21 8 8) "percentunit" [
        (target ''sum by (mode) (${rate ''node_cpu_seconds_total{mode!="idle"}''}) / scalar(count(node_cpu_seconds_total{mode="idle"}))'' "{{mode}}")
      ]
    ))
    (timeseries "Memory" (pos 8 21 8 8) "bytes" [
      (target "node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes" "used")
      (target "node_memory_Cached_bytes + node_memory_Buffers_bytes" "cache")
      (target "node_memory_SwapTotal_bytes - node_memory_SwapFree_bytes" "swap")
      (target "node_memory_MemTotal_bytes" "total")
    ])
    (timeseries "Load" (pos 16 21 8 8) "short" [
      (target "node_load1" "1m")
      (target "node_load5" "5m")
      (target "node_load15" "15m")
      (target ''count(node_cpu_seconds_total{mode="idle"})'' "cores")
    ])
    (timeseries "Network" (pos 0 29 8 8) "bps" [
      (target "sum(${rate ''node_network_receive_bytes_total{device!~"lo|veth.*|podman.*"}''}) * 8" "in")
      (target "sum(${rate ''node_network_transmit_bytes_total{device!~"lo|veth.*|podman.*"}''}) * 8" "out")
    ])
    (timeseries "Disk I/O" (pos 8 29 8 8) "Bps" [
      (target "sum by (device) (${rate ''node_disk_read_bytes_total{device=~"sd.*"}''})" "read {{device}}")
      (target "sum by (device) (${rate ''node_disk_written_bytes_total{device=~"sd.*"}''})" "write {{device}}")
    ])
    (bargauge "Filesystems" (pos 16 29 8 8)
      ''1 - node_filesystem_avail_bytes{fstype=~"ext4|vfat|nfs4", mountpoint=~"/|/boot|/srv/nas/.*"} / node_filesystem_size_bytes{fstype=~"ext4|vfat|nfs4", mountpoint=~"/|/boot|/srv/nas/.*"}''
      "{{mountpoint}}"
    )

    (row "Containers" 37)
    (stacked (
      timeseries "Container CPU" (pos 0 38 12 8) "percentunit" [
        (target (container (rate "podman_container_cpu_seconds_total")) "{{name}}")
      ]
    ))
    (stacked (
      timeseries "Container memory" (pos 12 38 12 8) "bytes" [
        (target (container "podman_container_mem_usage_bytes") "{{name}}")
      ]
    ))

    (row "GPU" 46)
    (timeseries "GPU utilization" (pos 0 47 8 8) "percentunit" [
      (target "nvidia_smi_utilization_gpu_ratio" "gpu")
      (target "nvidia_smi_utilization_memory_ratio" "memory")
      (target "nvidia_smi_utilization_encoder_ratio" "encoder")
      (target "nvidia_smi_utilization_decoder_ratio" "decoder")
    ])
    (timeseries "GPU memory" (pos 8 47 8 8) "bytes" [
      (target "nvidia_smi_memory_used_bytes" "used")
      (target "nvidia_smi_memory_total_bytes" "total")
    ])
    (timeseries "GPU temperature and power" (pos 16 47 8 8) "short" [
      (target "nvidia_smi_temperature_gpu" "°C")
      (target "nvidia_smi_power_draw_watts" "W")
    ])

    (row "Traffic" 55)
    (timeseries "Requests per host" (pos 0 56 8 8) "reqps" [
      (target "sum by (host) (${rate "caddy_http_requests_total"})" "{{host}}")
    ])
    (timeseries "5xx responses" (pos 8 56 8 8) "reqps" [
      (target "sum by (host) (${rate ''caddy_http_request_duration_seconds_count{code=~"5.."}''})" "{{host}}")
    ])
    (timeseries "p95 latency" (pos 16 56 8 8) "s" [
      (target "histogram_quantile(0.95, sum by (host, le) (${rate "caddy_http_request_duration_seconds_bucket"}))" "{{host}}")
    ])

    (row "Media" 64)
    (stat "Movies" (pos 0 65 4 4) "none" (thresholds [ ]) "radarr_movie_total")
    (stat "Movies missing" (pos 4 65 4 4) "none" (thresholds [ ]) "radarr_movie_missing_total")
    (stat "Series" (pos 8 65 4 4) "none" (thresholds [ ]) "sonarr_series_total")
    (stat "Episodes missing" (pos 12 65 4 4) "none" (thresholds [ ]) "sonarr_episode_missing_total")
    (stat "Download queue" (pos 16 65 4 4) "none" (thresholds
      [ ]
    ) "(sum(radarr_queue_total) or vector(0)) + (sum(sonarr_queue_total) or vector(0))")
    (stat "Health issues" (pos 20 65 4 4) "none" (thresholds [
      {
        color = "orange";
        value = 1;
      }
    ]) ''sum({__name__=~"(sonarr|radarr|prowlarr)_system_health_issues"}) or vector(0)'')
    (timeseries "Library size" (pos 0 69 12 8) "bytes" [
      (target "sum(radarr_movie_filesize_total)" "movies")
      (target "sum(sonarr_series_filesize_bytes)" "series")
    ])
    (timeseries "Downloaded" (pos 12 69 12 8) "short" [
      (target "radarr_movie_downloaded_total" "movies")
      (target "sonarr_episode_downloaded_total" "episodes")
      (target "prowlarr_indexer_enabled_total" "indexers enabled")
    ])

    (row "Postgres" 77)
    (
      stat "Postgres" (pos 0 78 4 8) "none" (thresholds [ ]) "pg_up"
      // {
        fieldConfig.defaults = {
          mappings = upDown;
          thresholds = thresholds [ ];
          color.mode = "thresholds";
        };
      }
    )
    (timeseries "Connections" (pos 4 78 6 8) "short" [
      (target ''sum by (datname) (pg_stat_database_numbackends{datname!~"template.*"})'' "{{datname}}")
    ])
    (timeseries "Database size" (pos 10 78 7 8) "bytes" [
      (target ''pg_database_size_bytes{datname!~"template.*"}'' "{{datname}}")
    ])
    (timeseries "Transactions" (pos 17 78 7 8) "ops" [
      (target "sum by (datname) (${rate ''pg_stat_database_xact_commit{datname!~"template.*"}''})" "{{datname}}")
    ])
  ];
in
{
  uid = "homelab";
  title = "Homelab";
  tags = [ "homelab" ];
  timezone = "browser";
  refresh = "1m";
  schemaVersion = 39;
  time = {
    from = "now-24h";
    to = "now";
  };
  panels = lib.imap1 (i: p: p // { id = i; }) panels;
}
