{ config, ... }:
let
  # Same images as the k8s deployment, so a backup from there restores cleanly.
  # nixpkgs only ships MongoDB 7 as a source build (unfree, not in the binary
  # cache), which needs far more RAM than this VM has, so both run as containers.
  unifiImage = "lscr.io/linuxserver/unifi-network-application:10.6.109";
  mongoImage = "docker.io/library/mongo:7.0.50";

  # Runs once, on an empty /var/lib/unifi-mongo. Same user and roles as on k8s;
  # the password comes from the sops env file instead of being hardcoded.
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
  # Mongo gets MONGO_INITDB_ROOT_USERNAME, MONGO_INITDB_ROOT_PASSWORD and MONGO_PASS
  # (read by the init script); UniFi only gets MONGO_PASS.
  sops.secrets.unifi-mongo-env = { };
  sops.secrets.unifi-env = { };

  virtualisation.oci-containers.containers = {
    unifi-mongo = {
      image = mongoImage;
      cmd = [ "--bind_ip" "127.0.0.1" ];
      environmentFiles = [ config.sops.secrets.unifi-mongo-env.path ];
      volumes = [
        "/var/lib/unifi-mongo:/data/db"
        "${initScript}:/docker-entrypoint-initdb.d/init-mongo.js:ro"
      ];
      extraOptions = [ "--network=host" ];
    };

    # Host network: device discovery (10001/udp) and STUN (3478/udp) need the
    # real LAN, and devices inform to 192.168.1.10:8080. Those ports are opened
    # in network.nix; 8443 stays closed and is only reached through Caddy.
    unifi = {
      image = unifiImage;
      dependsOn = [ "unifi-mongo" ];
      environment = {
        PUID = "1000";
        PGID = "1000";
        TZ = "Europe/Oslo";
        MEM_LIMIT = "1024"; # MB of Java heap; the VM is small during migration
        MONGO_HOST = "127.0.0.1";
        MONGO_PORT = "27017";
        MONGO_DBNAME = "unifi";
        MONGO_USER = "unifi";
        MONGO_AUTHSOURCE = "unifi";
      };
      environmentFiles = [ config.sops.secrets.unifi-env.path ]; # MONGO_PASS
      volumes = [ "/var/lib/unifi:/config" ];
      extraOptions = [ "--network=host" ];
    };
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/unifi 0750 root root -"
    "d /var/lib/unifi-mongo 0750 root root -"
  ];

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
