# Repository instructions

## Local context

If available, read `~/.agents/memory/MEMORY.md` and `~/.agents/projects/nix_config/memory/MEMORY.md` and follow the relevant linked notes. Keep personal notes outside this public repository. Never write secrets here.

After changing Nix files or flake.lock, stage the affected files and run `nix flake check --no-build`.

## Commit style

Use [Conventional Commits](https://www.conventionalcommits.org/): `type(scope): description`
Common types: `feat`, `fix`, `chore`, `docs`. Scope is usually the host (`nuc`, `bastion`) or a subsystem (`restic`, `agenix`). Example: `feat(nuc): add German keyboard layout`.

## What this repo is

A NixOS flake covering three hosts:

- **`nuc`** — Intel NUC running NixOS 26.11; primary workload is Home Assistant with a Zigbee/ZHA USB dongle. ZFS root, restic *client* backing up to `bastion`. The flake also builds a custom installer ISO bundling the r8125 2.5GbE driver and embedding this config at `/etc/nixos-config`.
- **`bastion`** — Hetzner VM running Vaultwarden (public, behind nginx with ACME) plus a restic REST *server* (append-only) and gatus, both reachable only over WireGuard.
- **`wsl`** — NixOS-WSL dev machine (Windows Subsystem for Linux). Default user `nixos`. Managed with Home Manager.

The nuc and bastion hosts are coupled through restic (nuc → bastion) and share the restic encryption passphrase.

## Key commands

```bash
# Apply configuration on the local host
sudo nixos-rebuild switch --flake .#nuc      # run on the NUC
sudo nixos-rebuild switch --flake .#bastion    # run on bastion
sudo nixos-rebuild switch --flake .#wsl      # run on WSL

# Test without making it permanent
sudo nixos-rebuild test --flake .#nuc

# Update all flake inputs
nix flake update

# Update only nixpkgs-unstable (e.g. for newer claude-code)
nix flake update nixpkgs-unstable

# Build the installer ISO (for nuc)
nix build .#isoImage

# Deploy from this machine to a fresh NUC over SSH
nix run github:nix-community/nixos-anywhere -- --flake .#nuc nixos@<nuc-ip>

# Post-upgrade health check (run ON the host, as root). Exits 0 only if every
# check passed, so it can gate an upgrade in a script.
nix run github:philipp-weiss/nix_config#healthcheck   # needs the commit pushed
sudo bash scripts/healthcheck.sh                      # local tree, no build
ssh <host> 'bash -s' < scripts/healthcheck.sh         # uncommitted changes
```

## Architecture

```
flake.nix               # Inputs (nixpkgs 26.11, nixpkgs-unstable, flake-parts, disko, agenix, agenix-rekey, nixos-wsl, home-manager); built with flake-parts (perSystem for isoImage/devShell/agenix-rekey wiring, flake.nixosConfigurations for nuc/bastion/wsl)
secrets/*.age           # Encrypted secrets (shared between hosts where applicable)
secrets/yubikey-identity.pub  # Master recipient (YubiKey) referenced from each host's age.rekey.masterIdentities
modules/
  common.nix            # Shared NixOS config imported by all hosts (nix experimental-features, allowUnfree)
home/
  common.nix            # Shared Home Manager config (zsh, starship, fzf, tmux, git, user packages)
scripts/
  healthcheck.sh        # Post-upgrade smoke test; dispatches on hostname. Exposed as the `healthcheck` flake package (perSystem in flake.nix)
hosts/
  nuc/
    default.nix         # Boot, networking, SSH, ZFS, restic client
    home-assistant.nix  # Home Assistant service + automations + Zigbee dongle access
    disk-config.nix     # disko declarative partitioning
    hardware-configuration.nix
  bastion/
    default.nix         # Boot, networking, SSH, nginx, ACME, autoUpgrade
    vaultwarden.nix     # Vaultwarden service
    restic-server.nix   # restic REST server (append-only) + weekly prune timer
    gatus.nix           # Status page + nightly-backup freshness check
    wireguard.nix       # WireGuard hub (10.42.0.0/24); accepts inbound UDP 51820
    hardware-configuration.nix
  wsl/
    default.nix         # WSL enable, defaultUser, home-manager wiring
```

Hardware-configuration files are auto-generated; do not edit by hand.

### nuc

**Storage** (`hosts/nuc/disk-config.nix`): NVMe (`/dev/nvme0n1`) → GPT → 512M vfat `/boot` + ZFS pool `rpool` (zstd compression). ZFS datasets: `root` `/`, `nix` `/nix`, `home` `/home`, `var` `/var`. Auto-scrub enabled. `services.zfs.autoSnapshot` keeps 7 daily snapshots, but **only for datasets carrying `com.sun:auto-snapshot=true`** — set on `home` and `var` in `disk-config.nix`, deliberately omitted on `nix` (reproducible, high churn) and `root` (near-empty on NixOS). Note that disko applies these properties at install time only: on an existing pool they must be set with `zfs set com.sun:auto-snapshot=true rpool/<dataset>`, otherwise the nightly timer runs and snapshots nothing.

**Home Assistant** (`services.home-assistant`): listens on `0.0.0.0:8123` (firewall opens 8123); extra components `zha`, `homeassistant_hardware`, `met`; `hass` user is in `dialout` for the Zigbee USB dongle. Inline automations control a Sonoff valve (`switch.sonoff_swv`) for garden watering — Mon/Wed/Sat 04:00 start in months 4–10 unless ≥3 mm rain forecast in the next 24 h, with an unconditional 06:30 stop.

**Restic backup** (client → bastion): nightly at 02:00, `/var/lib/hass` minus the SQLite recorder DB. Repository URL and password come from agenix secrets `restic-repository.age` and `restic-password.age`. Pruning runs server-side on bastion.

### wsl

**NixOS-WSL** dev machine. Default user `nixos` with zsh login shell. Imports `modules/common.nix` for shared nix settings. Home Manager (NixOS module, activated via `nixos-rebuild`) manages user environment via `home/common.nix`: zsh (with autosuggestions + syntax highlighting), starship prompt, fzf, tmux (vi keys, mouse), git config, and user packages (`claude-code` and `herdr` from `nixpkgs-unstable`).

### bastion

**Vaultwarden**: sets `configureNginx = true`; nginx reverse-proxy vhost is automatic at `vaultwarden.pweiss.org`.

**Restic REST server** (`hosts/bastion/restic-server.nix`): runs append-only on `0.0.0.0:8000`, firewall-restricted to `wg0`. There is **no nginx vhost for it** — nuc's client connects straight to `bastion:8000` over the VPN (plain HTTP inside the tunnel), so no certificate is involved. Pruning runs server-side every Sunday at 03:00 (the client cannot prune in append-only mode).

The only ACME certificate on bastion is `vaultwarden.pweiss.org`, and the only nginx vhost is the one Vaultwarden's `configureNginx` creates. Despite the `*.pweiss.org` DNS wildcard, `restic.pweiss.org` and `status.pweiss.org` are **not** served — requests for them land on the Vaultwarden vhost. Do not add public vhosts for these services without a deliberate decision: binding a backup server or status page to the internet is a step down from the current VPN-only posture.

**Status monitoring** (`hosts/bastion/gatus.nix`): gatus on `0.0.0.0:8080`, firewall-restricted to `wg0` — reachable at `http://bastion:8080` over the VPN, with no nginx vhost and no basic auth in front of it. Probes vaultwarden and the restic REST server every 5 min. A `restic-backup-check` systemd timer runs daily at 02:30 (as the `restic` user), stats `/var/lib/restic/nuc/snapshots` for files modified in the last 25h, and pushes success/failure to a gatus external endpoint (`cron_nightly-backup`); if no push arrives within 25h, gatus flips that endpoint to DOWN.

## VPN (WireGuard hub-and-spoke)

`bastion` is the hub: only host with a public UDP listener (51820, hostname `wireguard.pweiss.org`). `nuc` and `wsl` are spokes that dial the hub; inter-spoke traffic (and the phone) hairpins through bastion (kernel IP forwarding enabled). Internal subnet is `10.42.0.0/24` — bastion `.1`, nuc `.2`, wsl `.3`, phone `.10`. Names resolve via `networking.extraHosts` on each NixOS host. The restic REST server and gatus are bound publicly but firewall-restricted to `wg0`; Home Assistant is the same on nuc. Each host's WireGuard private key is an agenix secret (`secrets/wg-{bastion,nuc,wsl}.age`). nuc and bastion use agenix-rekey as usual; **wsl** uses base agenix with `age-plugin-yubikey` and `age.identityPaths = [ "/var/lib/agenix/yubikey-identity.txt" ]`, so the YubiKey must be attached on every WSL rebuild/reboot.

## agenix + agenix-rekey

Source secrets in `secrets/*.age` are encrypted **only** to a single master
identity (the YubiKey, recipient at `secrets/yubikey-identity.pub` and wired
into each host via `age.rekey.masterIdentities`). On build, agenix-rekey
re-encrypts each secret to the host's SSH key and writes the result to
`secrets/rekeyed/<host>/`. Those rekeyed files are committed so unattended
`system.autoUpgrade` can build without the YubiKey present.

Use the `agenix` CLI from the dev shell (it's the agenix-rekey wrapper, not
upstream agenix):

```bash
nix develop                              # drops you in a shell with `agenix`
agenix edit secrets/restic-password.age  # YubiKey touch required
agenix rekey -a                          # re-encrypt all secrets for all hosts
```

Then `git add secrets/rekeyed/ && git commit`.

Per-host rekey config lives in each host's NixOS module (`age.rekey.*`):
`hostPubkey` (the host's SSH ed25519 pub), `masterIdentities` (path to
`secrets/yubikey-identity.pub`), `storageMode = "local"`,
`localStorageDir = ../../secrets/rekeyed/<host>`.

Secrets are declared with `age.secrets.X.rekeyFile = ...` (not `.file`).

## Auto-upgrade

Both hosts run `system.autoUpgrade` daily at 04:00 with `allowReboot = true`, pulling `github:philipp-weiss/nix_config#<hostname>`. Pushed commits roll out automatically.

## Health checks

`scripts/healthcheck.sh` is the post-upgrade smoke test. One host-aware script
rather than one per host: the shared half (helpers, systemd state, pending
reboot, agenix secrets, WireGuard peers) is larger than any single host's
section, and shell has no cheap import — so it dispatches on hostname via
`case`. Per host it covers nginx/ACME/Vaultwarden/rest-server/gatus and backup
freshness on bastion; ZFS, r8125, Home Assistant (including a journal scan for
integration setup failures), the Zigbee dongle and the backup timer on nuc;
home-manager and the YubiKey hidraw path on wsl.

Two things to preserve when editing it:

- `bashOptions` in the flake package **drops `errexit`**. `writeShellApplication`
  emits its `set -o` lines before the script, so the default would abort on the
  first failing check instead of recording it and continuing.
- `runtimeInputs` carries only what the hosts lack (`jq`, `openssl`, plus
  curl/iproute2/wireguard-tools). `systemctl`, `journalctl` and `zpool` are
  deliberately left to `inheritPath` so they come from the running system
  rather than being pinned to the flake.

WireGuard peers are classified by pubkey: nuc↔bastion is a persistent link and
fails when stale, while wsl and the phone are roaming clients whose absence is
expected and must not produce noise. Add new peers to `peer_id()`.

## Notable constraints

- `networking.hostId` (`fdd62ac8`) is required by ZFS on nuc and must stay in sync with the pool.
- SSH password auth is disabled on both hosts; only the listed ed25519 keys can log in as root.
- The r8125 driver is bundled in the **ISO only**, not in the installed nuc system. It was originally in both because the in-tree `r8169` did not support this chipset at install time; as of kernel 6.18 it does, and `r8169` is the driver bound to `enp1s0`, negotiating 1Gb/s against a 1G uplink. The out-of-tree module was dropped from the host because an unused one still blocks every `nixos-rebuild` (autoUpgrade included) if it ever fails to build against a new kernel. Do **not** "fix" this by blacklisting `r8169` — that risks leaving nuc with no NIC, hence no wg0 and no SSH, recoverable only with physical access.
- `nixpkgs-unstable` is used only for packages that need bleeding-edge versions (currently `claude-code` and `herdr`). It is configured with `allowUnfree = true` separately from the main nixpkgs. Pass `unstable` via `specialArgs`/`extraSpecialArgs` to use it in modules.
