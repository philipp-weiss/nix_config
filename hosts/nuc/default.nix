{ config, ... }:
{
  imports = [
    ../../modules/wireguard-spoke.nix
    ../../modules/ssh.nix
    ../../modules/auto-upgrade.nix
    ./disk-config.nix
    ./hardware-configuration.nix
    ./home-assistant.nix
  ];

  # No r8125 here on purpose. The in-tree r8169 drives enp1s0 (it did not
  # support this chipset at install time, but does as of kernel 6.18) and
  # negotiates 1Gb/s, which matches the uplink. Carrying the out-of-tree
  # module unused is a liability: if it ever fails to build against a new
  # kernel, every nixos-rebuild for this host fails with it, autoUpgrade
  # included. The ISO still bundles it (see flake.nix) for installs onto
  # kernels where r8169 may not yet know the chipset.

  # Bootloader
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Network
  networking.hostName = "nuc";
  networking.hostId = "fdd62ac8"; # Required for ZFS
  networking.useDHCP = true;

  # ZFS
  boot.supportedFilesystems = [ "zfs" ];
  # Import rpool without -f so ZFS's hostid safeguard stays active (default
  # from 26.11). Verified: pool label hostid matches networking.hostId.
  boot.zfs.forceImportRoot = false;
  services.zfs.autoScrub.enable = true;
  services.zfs.autoSnapshot = {
    enable = true;
    frequent = 0;
    hourly = 0;
    daily = 7;
    weekly = 0;
    monthly = 0;
  };

  # Firewall
  networking.firewall.enable = true;

  age.rekey.hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGdwE7xHYwdbM2IETm3fIH+rxrVeY24Ofnc49Qb/siZb";

  # Restic backup of Home Assistant to bastion (append-only, prune runs server-side).
  # Freshness monitoring lives on bastion (filesystem-based check pushes to gatus).
  age.secrets.restic-rest-password.rekeyFile = ../../secrets/restic-rest-password.age;
  age.secrets.restic-password.rekeyFile = ../../secrets/restic-password.age;

  services.restic.backups.home-assistant = {
    repositoryFile = "/run/restic-backups-home-assistant/repo-url";
    passwordFile = config.age.secrets.restic-password.path;
    initialize = true;
    # Templating the URL here keeps only the basic-auth password in agenix; the
    # address lives in nix and can be changed without a YubiKey touch.
    backupPrepareCommand = ''
      set -e
      umask 077
      printf 'rest:http://nuc:%s@bastion:8000/nuc/' \
        "$(cat ${config.age.secrets.restic-rest-password.path})" \
        > /run/restic-backups-home-assistant/repo-url
    '';
    paths = [ "/var/lib/hass" ];
    exclude = [
      "/var/lib/hass/home-assistant_v2.db"
      "/var/lib/hass/home-assistant_v2.db-shm"
      "/var/lib/hass/home-assistant_v2.db-wal"
    ];
    timerConfig = {
      OnCalendar = "02:00";
      Persistent = true;
    };
  };

  system.autoUpgrade.dates = "07:00";

  system.stateVersion = "25.05";
}
