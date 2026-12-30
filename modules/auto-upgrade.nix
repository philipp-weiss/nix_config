{ config, ... }:
{
  nix.nixPath = [ "nixpkgs=flake:nixpkgs" ];

  system.autoUpgrade = {
    enable = true;
    flake = "github:philipp-weiss/nix_config#${config.networking.hostName}";
    allowReboot = true;
  };
}
