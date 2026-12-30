# Maintenance

## Updates

The flake tracks NixOS and Home Manager 26.11. The unstable package set supplies Vaultwarden, Claude Code, Codex, Pi and Herdr. The agent sandbox input follows unstable nixpkgs.

~~~bash
nix flake update nixpkgs-unstable
git diff -- flake.lock
nix flake check --no-build
nix build --no-link .#healthcheck
~~~

Use `nix flake update` for a full input refresh. Review the lockfile before publishing. WSL uses `sudo nixos-rebuild switch --flake .#wsl` in the checkout.

Bastion pulls main at 05:00 and the NUC at 07:00 Europe/Berlin time. Both allow automatic reboots. Keep NUC upgrades outside the watering window. [Home Assistant](../hosts/nuc/home-assistant.nix) opens the valve at 04:00 on Monday, Wednesday and Saturday from April through October when both rainfall totals are below 3 mm. The daily stop runs at 06:30.

For a manual deployment after pushing, run the matching command on the target machine.

~~~bash
# On bastion
sudo nixos-rebuild switch --flake github:philipp-weiss/nix_config#bastion
# On nuc
sudo nixos-rebuild switch --flake github:philipp-weiss/nix_config#nuc
~~~

## Verify and recover

Run `sudo nix run github:philipp-weiss/nix_config#healthcheck` on the target, or `sudo bash scripts/healthcheck.sh` from a local checkout. The package supplies extra tools such as jq and OpenSSL. Review warnings even when the command exits successfully.

The [script](../scripts/healthcheck.sh) checks systemd, pending reboots, decrypted secrets and WireGuard. On bastion it also checks web services, certificates and backup freshness. On the NUC it checks storage, networking, Home Assistant, Zigbee and the backup timer. On WSL it checks Home Manager and YubiKey device availability.

If a switch fails, keep the console open and inspect `systemctl --failed` and the affected unit's journal. To restore the preceding generation run `sudo nixos-rebuild switch --rollback` on that host. Verify services again and correct the published configuration before the next automatic upgrade. Application data requires [separate recovery](backups.md).
