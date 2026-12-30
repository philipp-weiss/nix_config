# Secrets and host keys

[agenix-rekey](../modules/secrets.nix) uses the YubiKey identity descriptor in [secrets](../secrets). Only the public descriptor belongs in Git. Its private key stays on the device. Source files are encrypted to that YubiKey. Rekeying produces a separate encrypted file for each consuming host under `secrets/rekeyed/<host>/`.

All three hosts, including WSL, decrypt at activation using their SSH host keys. The YubiKey is needed on the workstation for protected edits and rekeying. Unattended upgrades use the committed host files.

## Edit or add a secret

1. Attach the enrolled YubiKey and check the smart-card service. Start `nix develop` in the checkout to use the project's agenix-rekey CLI.
2. Run `agenix edit secrets/<name>.age` using the intended filename. Keep credentials out of shell arguments, editor backups and chat.
3. For a new secret, set `age.secrets.<name>.rekeyFile` in the consuming module. Reference `config.age.secrets.<name>.path` at runtime. Grant access only to the service that needs it.
4. Stage the encrypted source and module before running `agenix rekey -a`. Supply the PIN and touch locally when prompted. Abort on failure. Never deploy dummy values.
5. Check `git diff --cached --stat` for the expected source and rekeyed files, then run `nix flake check --no-build`. Include both encrypted forms with the configuration in the same change.

## Rotate the Vaultwarden admin token

Save a fresh random token in a password manager. Use Vaultwarden's interactive `vaultwarden hash` command to generate an Argon2id hash. Store its single `ADMIN_TOKEN` assignment inside `secrets/vaultwarden-admin.age` using the workflow above. Preserve the literal dollar signs. Never commit the unencrypted assignment.

[Vaultwarden](../hosts/bastion/vaultwarden.nix) reads the decrypted environment file through systemd. Check for overrides in the server's `config.json` if the setting appears ignored. Keep recovery access open during deployment. Test the new token at `/admin` in a fresh session and verify normal vault login separately.

## Replace a host key

Verify the installed system's SSH host public key through a trusted console. Update that host's `age.rekey.hostPubkey`, stage the change and rekey before deploying. Retain console access until decryption and WireGuard work. Changing a host key does not rotate the underlying application credentials.
