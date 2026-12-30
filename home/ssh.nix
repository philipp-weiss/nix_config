{ ... }:
let
  peers = (import ../lib/network.nix).peers;
  server = peer: {
    hostname = peer.address;
    user = "root";
    identityFile = "~/.ssh/id_ed25519_sk";
  };
in
{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      nuc = server peers.nuc;
      bastion = server peers.bastion;
    };
  };
}
