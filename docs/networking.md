# Networking

[Network definitions](../lib/network.nix) hold the addresses, public keys and endpoint. Update the [health check](../scripts/healthcheck.sh) peer map when rotating keys.

Bastion routes traffic between WireGuard peers. NUC, WSL and the phone contact the hub at `wireguard.pweiss.org:51820`. The NixOS hosts resolve short names through `networking.extraHosts`. WSL disables automatic hosts-file generation to preserve these entries. The phone uses VPN addresses directly.

| Service | Host | Access |
| --- | --- | --- |
| WireGuard | bastion | Public UDP 51820 |
| nginx | bastion | Public TCP 80 and 443 |
| SSH | bastion and nuc | TCP 22 over wg0 with an authorized hardware key |
| restic | bastion | HTTP 8000 over wg0 with basic authentication |
| Gatus | bastion | HTTP 8080 over wg0 |
| Home Assistant | nuc | HTTP 8123 over wg0 |

[Bastion](../hosts/bastion/default.nix) defines the Vaultwarden nginx vhost explicitly. ACME supplies the certificate for `vaultwarden.pweiss.org`, and nginx forwards to loopback port 8222. Wildcard DNS does not create vhosts. Keep restic and Gatus behind WireGuard.

The hub permits a single /32 per peer. Spokes route the VPN subnet through the hub, keep the connection alive and refresh DNS if the endpoint changes. The MTU of 1280 accommodates the measured WSL path.

## Troubleshooting

Run `sudo wg show wg0` on the affected host and check the latest handshake. Check DNS resolution on spokes and routing on the hub. If the VPN fails, use the Hetzner console for bastion or physical access for the NUC. WSL enables SSH for host key provisioning and leaves the firewall closed.
