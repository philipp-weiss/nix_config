# Repository instructions

## Start here

Read the [host overview](README.md) and the guide for the area being changed.
When available, read these private indexes and the relevant linked notes.

- `~/.agents/memory/MEMORY.md`
- `~/.agents/projects/nix_config/memory/MEMORY.md`

Keep personal notes outside this public repository.
Follow the [secrets workflow](docs/secrets.md) for all credentials.
Never put plaintext secrets or admin hashes in Nix, logs or Git.

## Change and validate

- Keep the three host definitions explicit in [flake.nix](flake.nix).
- Keep stable and unstable package sets separate. Pass unstable through module arguments.
- Stage the affected Nix files before evaluation so the flake sees new paths.
- Format changed Nix and shell files with `nix fmt`. Review the diff before staging.
- Run `nix flake check` for full validation. Use `--no-build` only for quick evaluation.
- After editing deployment logic, run `bash tests/deploy.sh` with simulated hosts.
- Apply WSL changes locally. Leave remote commands for the user to run on the target.
- Use [Conventional Commits](https://www.conventionalcommits.org/) when asked to commit.
  Scope by host or subsystem, for example `fix(nuc): restore backup timer`.
- CI promotes validated main commits to deploy for unattended upgrades. See [maintenance](docs/maintenance.md).

## Preserve host behavior

- Keep the NUC ZFS host ID in sync with the pool. Preserve the dataset properties
  described in [backups](docs/backups.md).
- Keep r8125 on the installer ISO. The installed NUC uses r8169.
  Blacklisting r8169 risks losing the NIC and remote access.
- Preserve the [VPN access boundaries](docs/networking.md), including SSH.
- Keep host and Home Manager state versions unchanged during routine upgrades.
- When changing peers, update `peer_id()` in [the health check](scripts/healthcheck.sh).
  The NUC and bastion need persistent handshakes. Roaming clients can be offline.
- Keep `errexit` disabled for the health check so failures accumulate.
  Use the running host's systemctl, journalctl and zpool via the inherited PATH.
- Keep [installation instructions](INSTALL.md) current when changing bootstrap steps.
