{ ... }:
let
  inherit (import ../lib/network.nix) peers;
in
{
  imports = [ ./secrets.nix ];

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  # Always re-resolve github: flake refs on build — no stale cache after a push.
  nix.settings.tarball-ttl = 0;
  nixpkgs.config.allowUnfree = true;

  time.timeZone = "Europe/Berlin";
  i18n.defaultLocale = "C.UTF-8";
  console.keyMap = "de-latin1";

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  # WireGuard peer names — same on every host on the mesh.
  networking.extraHosts = ''
    ${peers.bastion.address} bastion
    ${peers.nuc.address} nuc
    ${peers.wsl.address} wsl
  '';
}
