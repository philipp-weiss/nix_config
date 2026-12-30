{ config, pkgs, ... }:
{
  # agenix-rekey wiring — every host uses the same YubiKey master identity and
  # the same plugin. Per-host bits (hostPubkey) live in each host module.
  age.rekey = {
    # Interpolate the public identity so Nix materializes it independently of the flake source.
    masterIdentities = [ "${../secrets/yubikey-identity.pub}" ];
    storageMode = "local";
    localStorageDir = ../secrets/rekeyed + "/${config.networking.hostName}";
    agePlugins = [ pkgs.age-plugin-yubikey ];
  };
}
