{ lib, ... }:
let
  nas = "192.168.1.2";
  nfsOpts = [
    "nfsvers=4"
    "hard"
    "timeo=600"
    "retrans=3"
    "proto=tcp"
    "noatime"
    "_netdev"
    "x-systemd.automount"
    "x-systemd.idle-timeout=0"
  ];
  nfs = subdir: {
    device = "${nas}:/k8s/${subdir}";
    fsType = "nfs";
    options = nfsOpts;
  };
  bind = path: {
    device = path;
    fsType = "none";
    options = [
      "bind"
      "_netdev"
      "x-systemd.requires-mounts-for=${path}"
    ];
  };
in
{
  fileSystems = {
    "/srv/nas/videos" = nfs "pvc-ee63f261-ce3d-402c-a294-0c346f66a764";
    "/srv/nas/downloads" = nfs "pvc-d551bbcf-4c56-42f4-86df-2344884f065b";
    "/srv/nas/immich" = nfs "pvc-0642db7c-f423-40aa-9784-5458f319a60f";
    "/srv/nas/syncthing" = nfs "pvc-d2d9b673-4b69-4b0b-9a7a-dca493078216";

    "/srv/nas/smb" = {
      device = "${nas}:/tank/smb";
      fsType = "nfs";
      options = nfsOpts ++ [ "ro" ];
    };

    "/srv/backup/restic" = {
      device = "${nas}:/rpi-backup/restic";
      fsType = "nfs";
      options = nfsOpts;
    };

    "/tv" = bind "/srv/nas/videos/tv";
    "/movies" = bind "/srv/nas/videos/movies";
    "/data/tv" = bind "/srv/nas/videos/tv";
    "/data/movies" = bind "/srv/nas/videos/movies";
    "/downloads" = bind "/srv/nas/downloads";
  };

  boot.supportedFilesystems = [ "nfs" ];

  users.groups.media.gid = 1056;
  users.users.media = {
    isSystemUser = true;
    uid = 1057;
    group = "media";
  };
}
