# Installation

For a running system, use [maintenance](docs/maintenance.md). Before replacing a host, preserve recovery access and review [host key changes](docs/secrets.md). The encrypted files in Git target the existing machines.

## WSL workstation

1. Start a NixOS-WSL installation with the `nixos` user and flake support. Clone this project to `~/nix_config`.
2. If you have access to the private context repository, clone it separately with `git clone git@github.com:philipp-weiss/agent-context.git ~/.agents`. Home Manager links both assistants to `~/.agents/AGENTS.md`. Those links need the checkout to resolve.
3. Attach the YubiKey from Windows using usbipd. Verify it appears in `lsusb` inside WSL. For a replacement machine, arrange the new SSH host key and rekey the WSL secret from a working workstation first.
4. In the project directory, run `sudo nixos-rebuild switch --flake .#wsl`. Home Manager activates as part of the switch.
5. Check WireGuard and the user environment using the [health check](docs/maintenance.md).

For the separate agent network, connect the management tunnel from `~/agent-infra`
with `./scripts/control-wg up` if needed. Run `agent-enroll` as your regular user
with the SSH YubiKey attached. This uses the pinned controller SSH connection
to issue a single-use, five-minute key scoped to `tag:workstation`.
Verify with `tailscale status`. The client keeps its identity locally across
rebuilds. It ignores tailnet DNS and subnet routes and blocks incoming connections.

## NUC

**Installation repartitions the configured disk.** Verify the device in [disk-config.nix](hosts/nuc/disk-config.nix), keep a separate backup and confirm console access before proceeding.

1. Run `nix build .#isoImage` and flash the ISO under `result/iso/` to a USB drive. It includes the r8125 driver and a copy of the config at `/etc/nixos-config`.
2. Boot the NUC from USB in UEFI mode. Confirm network connectivity and installer SSH access.
3. Plan the installed host key and [rekey its secrets](docs/secrets.md). The live installer key may differ from the installed system key. Have console access available for first boot.
4. From the workstation, substitute the installer address and run the following command only once the disk and host identity are confirmed.

~~~bash
nix run github:nix-community/nixos-anywhere -- --flake .#nuc nixos@<nuc-ip>
~~~

After boot, verify ZFS, WireGuard, the Zigbee device and the [backup timer](docs/backups.md). SSH on the installed host is restricted to the VPN.

## Bastion

The [hardware configuration](hosts/bastion/hardware-configuration.nix) contains installation-specific filesystem UUIDs. Check these and the GRUB device before applying it to a replacement VM. Keep Hetzner console access until WireGuard and key-based SSH work. Restore application data separately from the Nix configuration.
