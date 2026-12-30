# Backups and recovery

## Home Assistant

[NUC](../hosts/nuc/default.nix) backs up `/var/lib/hass` to the append-only [restic server](../hosts/bastion/restic-server.nix) over WireGuard at 02:00 Europe/Berlin time. The recorder SQLite database and its WAL and SHM files are excluded. A restore will lack that history.

The client builds its repository URL in a restricted runtime directory using the REST password from agenix. Both hosts use the same encrypted repository password. Bastion runs pruning locally on Sundays at 03:00 and keeps seven daily, four weekly and three monthly recovery points.

At 02:45 bastion checks for a snapshot modified since 02:00 and reports to Gatus. Before the deadline the manual check accepts yesterday's backup. A separate 25-hour heartbeat catches missing reports. A recent snapshot alone does not establish that the data can be restored.

## Test a restore

On bastion, as root, check available space and select a snapshot from the list. Restore into an isolated directory and protect it like the original data.

~~~bash
export RESTIC_REPOSITORY=/var/lib/restic/nuc
export RESTIC_PASSWORD_FILE=/run/agenix/restic-password
restic snapshots
restic check
restore_dir=$(mktemp -d)
restic restore latest --target "$restore_dir"
ls -ld "$restore_dir/var/lib/hass"
~~~

For recovery, inspect the restored files first. Stop Home Assistant on the NUC, preserve the current data, transfer the selected files over the VPN with ownership and permissions intact, then restart and verify integrations. Remove the temporary copy when finished.

## Local recovery points

The NUC retains seven daily ZFS snapshots for `rpool/home` and `rpool/var`. Disko sets the opt-in property at installation. On existing pools verify it with `zfs get com.sun:auto-snapshot rpool/home rpool/var` and inspect `zfs list -t snapshot`. The property must be true for both datasets.

Vaultwarden writes local backups to `/var/backup/vaultwarden` on bastion. This repository defines no off-host copy for Vaultwarden. Confirm independent recovery coverage before replacing the VM.
