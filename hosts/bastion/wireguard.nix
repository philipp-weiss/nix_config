{ config, ... }:
let
  network = import ../../lib/network.nix;
  inherit (network) peers;
in
{
  age.secrets.wg-bastion-private.rekeyFile = ../../secrets/wg-bastion.age;

  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;
  networking.firewall.allowedUDPPorts = [ network.port ];

  networking.wireguard.interfaces.wg0 = {
    ips = [ (network.interfaceAddress peers.bastion) ];
    listenPort = network.port;
    privateKeyFile = config.age.secrets.wg-bastion-private.path;
    inherit (network) mtu;

    peers =
      map
        (peer: {
          inherit (peer) publicKey;
          allowedIPs = [ "${peer.address}/32" ];
        })
        [
          peers.nuc
          peers.wsl
          peers.phone
        ];
  };
}
