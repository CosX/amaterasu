{ lib, ... }:
let
  nas = "192.168.1.2";
  # Same options the nfs-csi-2 StorageClass used.
  nfsOpts = [ "nfsvers=4" "hard" "timeo=600" "retrans=3" "proto=tcp" "noatime" "_netdev" "x-systemd.automount" "x-systemd.idle-timeout=0" ];
  nfs = subdir: {
    device = "${nas}:/k8s/${subdir}";
    fsType = "nfs";
    options = nfsOpts;
  };
  bind = path: {
    device = path;
    fsType = "none";
    options = [ "bind" "x-systemd.requires-mounts-for=${path}" ];
  };
in
{
  # The existing nfs-csi PV subdirectories on the NAS, mounted as-is.
  fileSystems = {
    "/srv/nas/videos" = nfs "pvc-ee63f261-ce3d-402c-a294-0c346f66a764"; # jellyfin-videos (movies/, tv/)
    "/srv/nas/downloads" = nfs "pvc-d551bbcf-4c56-42f4-86df-2344884f065b"; # qbitt-download (movies/, tv/)
    "/srv/nas/immich" = nfs "pvc-0642db7c-f423-40aa-9784-5458f319a60f"; # immich library
    "/srv/nas/syncthing" = nfs "pvc-d2d9b673-4b69-4b0b-9a7a-dca493078216"; # syncthing data

    # Bind mounts that recreate the in-container paths the *arr apps, Jellyfin and
    # qBittorrent stored in their databases, so their libraries need no reconfiguring.
    "/tv" = bind "/srv/nas/videos/tv";
    "/movies" = bind "/srv/nas/videos/movies";
    "/data/tv" = bind "/srv/nas/videos/tv";
    "/data/movies" = bind "/srv/nas/videos/movies";
    "/downloads" = bind "/srv/nas/downloads";
  };

  boot.supportedFilesystems = [ "nfs" ];

  # Owner of the media files on the NAS (linuxserver PUID/PGID used in k8s).
  users.groups.media.gid = 1056;
  users.users.media = {
    isSystemUser = true;
    uid = 1057;
    group = "media";
  };
}
