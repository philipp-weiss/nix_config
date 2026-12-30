# NixOS configuration

One flake manages three x86-64 Linux systems. Start with [installation](INSTALL.md) for a new machine or [maintenance](docs/maintenance.md) to update an existing one.

| Host | Role | Configuration |
| --- | --- | --- |
| [nuc](hosts/nuc/default.nix) | Intel NUC with ZFS, Home Assistant and Zigbee | Sends nightly restic backups to bastion |
| [bastion](hosts/bastion/default.nix) | Hetzner VM and WireGuard hub | Runs Vaultwarden, Gatus and the restic server |
| [wsl](hosts/wsl/default.nix) | NixOS-WSL development machine | Home Manager, Rust, VS Code and coding assistants |

~~~mermaid
flowchart LR
  Internet -->|HTTPS| Vault[Vaultwarden on bastion]
  WSL <-->|WireGuard| Hub[bastion]
  Phone <-->|WireGuard| Hub
  Hub <-->|WireGuard| NUC[nuc]
  NUC -->|restic over VPN| Hub
~~~

## Common tasks

After [CI](https://github.com/philipp-weiss/nix_config/actions) promotes your commit to `deploy`, run [`./deploy`](docs/maintenance.md) from WSL to switch all three hosts, checking each one before continuing. Use `./deploy --preview` to print the commands offline.

For local validation and a WSL-only switch from the working tree, run the following commands.

~~~bash
nix fmt              # Format Nix and shell files and run ShellCheck
nix flake check      # Validate all hosts, formatting and lint rules
sudo nixos-rebuild switch --flake .#wsl
~~~

## Where to make changes

- [flake.nix](flake.nix) selects inputs, hosts, the installer ISO and the development shell.
- [hosts](hosts) contains per-machine settings and services. [modules](modules) contains shared NixOS configuration.
- [home](home) manages the WSL user environment.
- [Networking](docs/networking.md) covers WireGuard, SSH and service exposure.
- [Secrets](docs/secrets.md) explains YubiKey enrollment dependencies, rekeying and admin token rotation.
- [Backups](docs/backups.md) covers retention, monitoring and restore checks.
- [Maintenance](docs/maintenance.md) covers upgrades, health checks and rollback.

See [open work](TODO.md) and [coding assistant instructions](AGENTS.md).
