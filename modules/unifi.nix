{ config, ... }:
let
  unifiImage = "lscr.io/linuxserver/unifi-network-application:10.6.111@sha256:cddabd63d5a1a4f11f476e26e889b679b368131b968047a26d4b81cc3c513f91";
  mongoImage = "docker.io/library/mongo:7.0.50@sha256:2e7d41a1f44c2298ee549ab9be485f1e09fc80864b39d55b2a738d7bd8651208";

  initScript = builtins.toFile "init-mongo.js" ''
    db.getSiblingDB("admin").createRole({
      role: "unifiFsync",
      privileges: [{ resource: { cluster: true }, actions: ["fsync"] }],
      roles: []
    });
    db.getSiblingDB("unifi").createUser({
      user: "unifi",
      pwd: process.env.MONGO_PASS,
      roles: [
        { role: "clusterMonitor", db: "admin" },
        { role: "unifiFsync", db: "admin" },
        { role: "dbOwner", db: "unifi" },
        { role: "dbOwner", db: "unifi_stat" },
        { role: "dbOwner", db: "unifi_audit" },
        { role: "dbOwner", db: "unifi_restore" },
        { role: "dbOwner", db: "ace_stat" }
      ]
    });
  '';
in
{
  sops.secrets.unifi-mongo-env = { };
  sops.secrets.unifi-env = { };

  virtualisation.oci-containers.containers = {
    unifi-mongo = {
      image = mongoImage;
      cmd = [
        "--bind_ip"
        "127.0.0.1"
      ];
      environmentFiles = [ config.sops.secrets.unifi-mongo-env.path ];
      volumes = [
        "/var/lib/unifi-mongo:/data/db"
        "${initScript}:/docker-entrypoint-initdb.d/init-mongo.js:ro"
      ];
      extraOptions = [ "--network=host" ];
    };

    unifi = {
      image = unifiImage;
      dependsOn = [ "unifi-mongo" ];
      environment = {
        PUID = "1000";
        PGID = "1000";
        TZ = "Europe/Oslo";
        MEM_LIMIT = "1024";
        MONGO_HOST = "127.0.0.1";
        MONGO_PORT = "27017";
        MONGO_DBNAME = "unifi";
        MONGO_USER = "unifi";
        MONGO_AUTHSOURCE = "unifi";
      };
      environmentFiles = [ config.sops.secrets.unifi-env.path ];
      volumes = [ "/var/lib/unifi:/config" ];
      extraOptions = [ "--network=host" ];
    };
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/unifi 0750 1000 1000 -"
    "d /var/lib/unifi-mongo 0750 999 root -"
  ];

  homelab.vhosts.unifi = {
    upstream = "https://127.0.0.1:8443";
    extraConfig = ''
      transport http {
        tls_insecure_skip_verify
      }
    '';
  };
}
