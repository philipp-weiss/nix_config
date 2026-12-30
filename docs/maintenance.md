# Maintenance

## Continuous integration

[CI](../.github/workflows/ci.yml) runs on pushes to `main` and pull requests targeting it. It tests deployment with simulated hosts, evaluates all three systems and runs the flake checks, including the healthcheck build. It skips full system and ISO builds. New commits cancel superseded runs on the same ref.

Only a successful push run on the current tip of `main` can advance `deploy` through the workflow. The promotion job needs repository contents write permission. Keep `deploy` reserved for CI. A failed check leaves it at the last promoted commit. Check [Actions](https://github.com/philipp-weiss/nix_config/actions) if promotion stalls.

**First rollout** — wait for the first successful promotion, then run `./deploy nuc bastion` from WSL. Until each server switches, its existing timer still follows `main`.

## Deploy from WSL

From the checkout, after pushing to main, run [the deployment script](../deploy) yourself with WireGuard connected and the SSH YubiKey attached.

~~~bash
./deploy                 # All three hosts
./deploy nuc             # Just Home Assistant's host
./deploy bastion wsl     # Selected hosts
./deploy --preview       # Print commands without contacting any host
~~~

The script checks that local HEAD matches both GitHub branches in one lookup and pins every rebuild to that commit. It exits immediately if CI is pending or failed. Local edits are excluded. It uses the root SSH aliases for the NUC and bastion, then local sudo for WSL. Touch the YubiKey when prompted. The order keeps the WireGuard hub and workstation available for earlier switches.

After each successful switch, the script runs the [health check](../scripts/healthcheck.sh) as root from the same commit, in the same session. Warnings allow deployment to continue. A failed switch or health check stops deployment before the next host. Any completed switches stay applied, including a host whose health check failed. If SSH disconnects, verify the host's active generation before retrying the remaining hosts. Use the health check below to verify services.

## Formatting and linting

Run `nix fmt` from the repository root to format Nix with nixfmt and shell scripts with shfmt. ShellCheck also checks the scripts, including `deploy`. Review the changes before staging. Generated hardware configurations are excluded.

Run `nix flake check` to evaluate all hosts and enforce formatting, ShellCheck, deadnix and statix without editing the checkout. The faster `--no-build` option skips running these checks. The [statix configuration](../statix.toml) allows dotted NixOS options and module arguments of the form `{ ... }:`.

## Updates

The flake tracks NixOS and Home Manager 26.11. The unstable package set supplies Vaultwarden, Claude Code, Codex, Pi and Herdr. The agent sandbox input follows unstable nixpkgs.

~~~bash
nix flake update nixpkgs-unstable
git diff -- flake.lock
nix flake check
~~~

Use `nix flake update` for a full input refresh. Review the lockfile before publishing. WSL uses `sudo nixos-rebuild switch --flake .#wsl` in the checkout.

Bastion pulls `deploy` at 05:00 and the NUC at 07:00 Europe/Berlin time. Both allow automatic reboots. Keep NUC upgrades outside the watering window. [Home Assistant](../hosts/nuc/home-assistant.nix) opens the valve at 04:00 on Monday, Wednesday and Saturday from April through October when both rainfall totals are below 3 mm. The daily stop runs at 06:30.

For a manual deployment after pushing, run the matching command on the target machine.

~~~bash
# On bastion
sudo nixos-rebuild switch --flake github:philipp-weiss/nix_config/deploy#bastion
# On nuc
sudo nixos-rebuild switch --flake github:philipp-weiss/nix_config/deploy#nuc
~~~

## Verify and recover

Run `sudo nix run github:philipp-weiss/nix_config/deploy#healthcheck` on the target, or `sudo bash scripts/healthcheck.sh` from a local checkout. The package supplies extra tools such as jq and OpenSSL. Review warnings even when the command exits successfully.

The [script](../scripts/healthcheck.sh) checks systemd, pending reboots, decrypted secrets and WireGuard. On bastion it also checks web services, certificates and backup freshness. On the NUC it checks storage, networking, Home Assistant, Zigbee and the backup timer. On WSL it checks Home Manager and YubiKey device availability.

If a switch fails, keep the console open and inspect `systemctl --failed` and the affected unit's journal. To restore the preceding generation run `sudo nixos-rebuild switch --rollback` on that host. Verify services again and correct the published configuration before the next automatic upgrade. Application data requires [separate recovery](backups.md).
