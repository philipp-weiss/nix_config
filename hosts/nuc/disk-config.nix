{ ... }:
{
  disko.devices = {
    disk.main = {
      device = "/dev/nvme0n1";
      type = "disk";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            size = "512M";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
          zfs = {
            size = "100%";
            content = {
              type = "zfs";
              pool = "rpool";
            };
          };
        };
      };
    };

    zpool.rpool = {
      type = "zpool";
      options = {
        ashift = "12";
      };
      rootFsOptions = {
        compression = "zstd";
        mountpoint = "none";
        acltype = "posixacl";
        xattr = "sa";
      };
      datasets = {
        root = {
          type = "zfs_fs";
          mountpoint = "/";
          options.mountpoint = "legacy";
        };
        nix = {
          type = "zfs_fs";
          mountpoint = "/nix";
          # No auto-snapshot: reproducible from the flake, and it churns hard
          # on every rebuild and GC, so snapshots cost space for nothing.
          options.mountpoint = "legacy";
        };
        home = {
          type = "zfs_fs";
          mountpoint = "/home";
          options = {
            mountpoint = "legacy";
            # services.zfs.autoSnapshot only snapshots datasets carrying this
            # property; without it the nightly timer runs and takes nothing.
            "com.sun:auto-snapshot" = "true";
          };
        };
        var = {
          type = "zfs_fs";
          mountpoint = "/var";
          options = {
            mountpoint = "legacy";
            # Holds /var/lib/hass, so this is the one worth snapshotting.
            "com.sun:auto-snapshot" = "true";
          };
        };
      };
    };
  };
}
