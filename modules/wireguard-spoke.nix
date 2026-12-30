{ config, ... }:
let
  network = import ../lib/network.nix;
  inherit (config.networking) hostName;
  secret = "wg-${hostName}-private";
in
{
  age.secrets.${secret}.rekeyFile = ../secrets + "/wg-${hostName}.age";

  networking.wireguard.interfaces.wg0 = {
    ips = [ (network.interfaceAddress network.peers.${hostName}) ];
    privateKeyFile = config.age.secrets.${secret}.path;
    inherit (network) mtu;
    peers = [
      {
        inherit (network.peers.bastion) publicKey;
        allowedIPs = [ network.subnet ];
        endpoint = "${network.endpointHost}:${toString network.port}";
        persistentKeepalive = 25;
        # Retry after DNS failures at boot and follow later address changes.
        dynamicEndpointRefreshSeconds = 300;
        dynamicEndpointRefreshRestartSeconds = 10;
      }
    ];
  };
}
