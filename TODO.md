# TODO

Open items that aren't blocking but should be tackled eventually.

## Migrate age secrets to post-quantum encryption

Address the [age warning](https://age-encryption.org/pq-warning) for both
the YubiKey-encrypted source files and the copies encrypted to SSH host keys.

- [ ] Verify agenix and agenix-rekey support a hybrid YubiKey identity and
  dedicated post-quantum age identities for unattended host activation.
- [ ] Plan recovery and rollback before changing keys. Pilot on WSL, then
  migrate one server at a time. Keep old identities until recovery is tested.
- [ ] Rotate the underlying secrets after migration. Re-encryption alone
  cannot protect copies already published in Git history.

## DNS for VPN hostnames (phone has none)

NixOS hosts on the WG mesh resolve `bastion` / `nuc` / `wsl` via
`networking.extraHosts`. The phone has no equivalent — it reaches services
by raw IP (`http://10.42.0.2:8123` for HA, `http://10.42.0.1:8080` for
gatus). That's fine while the addressing is stable, but bookmarks and the
HA companion app config break the moment any IP changes.

Likely fix: small DNS resolver on bastion (unbound or dnsmasq), serving an
internal zone like `vpn.pweiss.org` that maps to the WG IPs. Push it to
phone clients via the WG `DNS = 10.42.0.1` line in their tunnel config —
the WireGuard app installs that resolver only while the tunnel is up, so
off-VPN DNS stays unchanged.

## Dendritic pattern — auto-import modules

Investigate the dendritic flake-parts pattern for organizing this repo:
modules are auto-discovered by walking a directory tree instead of being
explicitly listed in `flake.nix` / each host's `imports`. With three hosts
and a small handful of shared modules the current layout is fine, but as
`modules/common.nix` keeps absorbing config it'll grow. Worth a look.
