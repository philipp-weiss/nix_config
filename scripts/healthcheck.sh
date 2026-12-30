#!/usr/bin/env bash
# Post-upgrade smoke test. Run on the host itself, as root:
#
#   ssh bastion 'bash -s' < scripts/healthcheck.sh
#   ssh nuc     'bash -s' < scripts/healthcheck.sh
#
# Exits 0 only if every check passed, so it can gate an upgrade in a script.
# gatus stays the continuous monitor; this is the point-in-time check you run
# right after a switch, before you walk away from it.

set -uo pipefail

# Shared with bastion's Gatus timer. Before 02:45 the current backup
# still has time to finish, so only yesterday's run is due.
backup_fresh() {
  local day=today cutoff snapshot
  if (( 10#$(date +%H%M) < 245 )); then
    day=yesterday
  fi
  # GNU find's -newermt is exclusive. Include exactly 02:00:00.
  cutoff=$(date -d "$day 01:59:59.999999999" +%s.%N) || return 1
  snapshot=$(find "$1" -type f -newermt "@$cutoff" -print -quit) || return 1
  [[ -n $snapshot ]]
}

snapshots=/var/lib/restic/nuc/snapshots
if [[ ${1:-} == --backup-fresh ]]; then
  backup_fresh "$snapshots"
  exit $?
fi

PASS=0
FAIL=0
WARN=0

ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; PASS=$((PASS + 1)); }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$1"; FAIL=$((FAIL + 1)); }
warn() { printf '  \033[33m!\033[0m %s\n' "$1"; WARN=$((WARN + 1)); }
head_() { printf '\n\033[1m%s\033[0m\n' "$1"; }

# check <description> <command...>
check() {
  local desc="$1"; shift
  local out
  if out=$("$@" 2>&1); then
    ok "$desc"
  else
    bad "$desc"
    [ -n "$out" ] && printf '      %s\n' "$(echo "$out" | head -3 | tr '\n' ' ')"
  fi
}

# http_is <description> <url> <expected-code> [curl args...]
http_is() {
  local desc="$1" url="$2" want="$3"; shift 3
  local got
  got=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 15 "$@" "$url" 2>/dev/null)
  if [ "$got" = "$want" ]; then
    ok "$desc ($got)"
  else
    bad "$desc (got ${got:-no response}, want $want)"
  fi
}

# Peer pubkey -> "name class". nuc<->bastion is a persistent server link with
# persistentKeepalive, so a missing handshake there is a real fault. wsl and
# the phone are roaming clients that are legitimately offline most of the
# time; failing on those would make the whole check noise.
peer_id() {
  case "$1" in
    "BKNkYpqKg85eW75N7R/11PRTq8PT0WDAQbj30j+rqgw=") echo "nuc persistent" ;;
    "fV8gh4dAemQPTkaY6ilyeB+wniPHZAHtE+6bv/Kf41U=") echo "bastion persistent" ;;
    "Kq0pFTrJ8UxONdA02hvqRM4UTIIRF42hZWitjS/GPzw=") echo "wsl roaming" ;;
    "mblrjxYiroKE66ZzzZ4/oteUfNiX1YxgCCz+y4qM7wY=") echo "phone roaming" ;;
    *) echo "${1:0:12}… roaming" ;;
  esac
}

unit_active() {
  if systemctl is-active --quiet "$1"; then
    ok "$1 active"
  else
    bad "$1 is $(systemctl is-active "$1" 2>&1)"
  fi
}

# A timer is only useful if it is loaded AND has a next elapse scheduled.
timer_armed() {
  local next
  if ! systemctl is-active --quiet "$1"; then
    bad "$1 not active"
    return
  fi
  next=$(systemctl show "$1" -p NextElapseUSecRealtime --value 2>/dev/null)
  if [ -n "$next" ] && [ "$next" != "n/a" ] && [ "$next" != "0" ]; then
    ok "$1 armed (next: $(systemctl show "$1" -p NextElapseUSecRealtime --value))"
  else
    warn "$1 active but no next elapse scheduled"
  fi
}

# Last run of a oneshot service: Result=success and a non-zero exit timestamp.
last_run_ok() {
  local svc="$1" result ts
  result=$(systemctl show "$svc" -p Result --value 2>/dev/null)
  ts=$(systemctl show "$svc" -p ExecMainExitTimestamp --value 2>/dev/null)
  if [ -z "$ts" ]; then
    warn "$svc has not run yet since boot"
  elif [ "$result" = "success" ]; then
    ok "$svc last run succeeded ($ts)"
  else
    bad "$svc last run result=$result ($ts)"
  fi
}

[ "$(id -u)" -eq 0 ] || warn "not running as root — agenix, WireGuard and nginx checks will be incomplete"

HOST=$(hostname)
printf '\033[1m=== healthcheck: %s ===\033[0m\n' "$HOST"
printf 'nixos-version: %s\n' "$(nixos-version)"
printf 'uptime:        %s\n' "$(uptime -p 2>/dev/null || uptime 2>/dev/null || echo unknown)"

head_ "System state"

# is-system-running returns non-zero when degraded, which is exactly the
# signal we want after an upgrade: some unit failed to come back.
state=$(systemctl is-system-running 2>&1)
if [ "$state" = "running" ]; then
  ok "systemd state: running"
else
  bad "systemd state: $state"
  systemctl list-units --failed --no-legend --plain 2>/dev/null \
    | awk '{print "      failed: " $1}'
fi

# After a kernel/initrd/systemd change, switch activates but the machine is
# still on the old kernel until it reboots. autoUpgrade's allowReboot only
# triggers on some changes, so check explicitly.
if [ -e /run/booted-system ] && [ -e /run/current-system ]; then
  stale=""
  for c in kernel initrd systemd; do
    if [ "$(readlink -f /run/booted-system/$c 2>/dev/null)" \
      != "$(readlink -f /run/current-system/$c 2>/dev/null)" ]; then
      stale="$stale $c"
    fi
  done
  if [ -z "$stale" ]; then
    ok "booted system matches current system"
  else
    warn "reboot needed — changed since boot:$stale"
  fi
fi

head_ "Secrets (agenix)"

if [ -d /run/agenix ] && [ ! -r /run/agenix ]; then
  # Without root the glob below matches nothing, which would look like
  # missing secrets rather than missing permission.
  warn "/run/agenix not readable — skipping secrets checks (re-run as root)"
elif [ -d /run/agenix ]; then
  n=0
  for s in /run/agenix/*; do
    [ -e "$s" ] || continue
    n=$((n + 1))
    if [ -s "$s" ]; then
      ok "secret decrypted: $(basename "$s")"
    else
      bad "secret empty: $(basename "$s")"
    fi
  done
  [ "$n" -eq 0 ] && bad "/run/agenix exists but contains no secrets"
else
  bad "/run/agenix missing — secrets were not decrypted"
fi

head_ "WireGuard"

if command -v wg >/dev/null 2>&1; then
  if ip link show wg0 >/dev/null 2>&1; then
    ok "wg0 interface up"
    # Dumping peers needs CAP_NET_ADMIN; a denied dump is not "no peers".
    if ! wg show wg0 dump >/dev/null 2>&1; then
      warn "cannot read wg0 peers — skipping peer checks (re-run as root)"
    else
      # A peer with no handshake in 3 min is not passing traffic.
      peers=0
      while read -r key hs; do
        [ -z "$key" ] && continue
        peers=$((peers + 1))
        now=$(date +%s)
        read -r pname pclass <<<"$(peer_id "$key")"
        # Rekey happens roughly every 2 min on an active link; 300s leaves
        # margin without hiding a genuinely dead tunnel.
        if [ "${hs:-0}" -eq 0 ] 2>/dev/null; then
          if [ "$pclass" = "persistent" ]; then
            bad "peer $pname never handshaked — tunnel is down"
          else
            ok "peer $pname offline (roaming client, expected)"
          fi
        else
          age=$((now - hs))
          if [ "$age" -lt 300 ]; then
            ok "peer $pname handshake ${age}s ago"
          elif [ "$pclass" = "persistent" ]; then
            bad "peer $pname last handshake ${age}s ago — tunnel is stale"
          else
            ok "peer $pname idle (${age}s since handshake, roaming client)"
          fi
        fi
      done < <(wg show wg0 dump 2>/dev/null | tail -n +2 | awk '{print $1, $5}')
      [ "$peers" -eq 0 ] && bad "wg0 has no peers configured"
    fi
  else
    bad "wg0 interface missing"
  fi
else
  warn "wg not in PATH — skipping WireGuard checks"
fi

case "$HOST" in

bastion)
  head_ "nginx + TLS"
  unit_active nginx.service
  # nginx is not in the system PATH on this host; take the binary from the
  # unit that is actually running.
  nginx_bin=$(systemctl show nginx.service -p ExecStart --value 2>/dev/null \
    | sed -n 's/.*path=\([^ ;]*\).*/\1/p' | head -1)
  if [ -x "${nginx_bin:-}" ]; then
    check "nginx config valid" "$nginx_bin" -t
  else
    warn "nginx binary not resolvable — skipping config test"
  fi

  # ACME: mirror gatus's own 168h threshold so the two agree.
  # Discover ACME certs from the units systemd actually has, rather than
  # hardcoding domains. /var/lib/acme keeps directories for certs that were
  # removed from the config, so reading the filesystem would flag long-dead
  # leftovers as expiring.
  mapfile -t acme_domains < <(systemctl list-unit-files 'acme-*.service' \
    --no-legend --plain 2>/dev/null | awk '{print $1}' \
    | sed -n 's/^acme-\(.*\)\.service$/\1/p' \
    | grep -vx 'setup' | grep -v '^order-renew-' | grep -v '^account-')
  if [ "${#acme_domains[@]}" -eq 0 ]; then
    warn "no ACME certificates declared on this host"
  fi
  for d in "${acme_domains[@]}"; do
    cert="/var/lib/acme/$d/cert.pem"
    if command -v openssl >/dev/null 2>&1 && [ -r "$cert" ]; then
      if openssl x509 -in "$cert" -noout -checkend 604800 >/dev/null 2>&1; then
        ok "cert $d valid >7d (until $(openssl x509 -in "$cert" -noout -enddate | cut -d= -f2))"
      else
        bad "cert $d expires within 7 days"
      fi
    else
      # No openssl in the system PATH — ask curl for the served chain instead.
      # This also proves the cert nginx is actually presenting, not just the
      # one on disk.
      exp=$(curl -sS --max-time 15 -o /dev/null -w '%{certs}' \
        "https://$d/" 2>/dev/null | sed -n 's/^Expire date: *//p' | head -1)
      if [ -z "$exp" ]; then
        warn "cert $d: could not read expiry (no openssl, no cert chain returned)"
      else
        exp_ts=$(date -d "$exp" +%s 2>/dev/null)
        now_ts=$(date +%s)
        if [ -n "$exp_ts" ] && [ "$exp_ts" -gt $((now_ts + 604800)) ]; then
          ok "cert $d valid >7d (until $exp)"
        elif [ -n "$exp_ts" ]; then
          bad "cert $d expires within 7 days ($exp)"
        else
          warn "cert $d: unparseable expiry '$exp'"
        fi
      fi
    fi
  done

  head_ "Vaultwarden"
  unit_active vaultwarden.service
  http_is "vaultwarden on loopback" http://127.0.0.1:8222/ 200
  http_is "vaultwarden via public HTTPS" https://vaultwarden.pweiss.org/ 200

  head_ "restic REST server"
  unit_active restic-rest-server.service
  # htpasswd-protected: an unauthenticated 401 proves it is alive and guarded.
  http_is "rest-server responds (unauth)" http://127.0.0.1:8000/ 401
  timer_armed restic-prune-nuc.timer

  if backup_fresh "$snapshots"; then
    ok "nuc backup present for the latest due window"
  else
    bad "no fresh nuc backup or unreadable snapshot directory"
  fi

  head_ "gatus"
  unit_active gatus.service
  http_is "gatus UI" http://127.0.0.1:8080/ 200
  timer_armed restic-backup-check.timer

  # Read gatus's own verdict when jq is available; it is the authority on
  # whether the probes have been passing, not just reachable right now.
  if command -v jq >/dev/null 2>&1; then
    if statuses=$(curl -sS --max-time 15 http://127.0.0.1:8080/api/v1/endpoints/statuses 2>/dev/null); then
      while read -r name success; do
        case "$success" in
          true)  ok "gatus endpoint $name: last probe up" ;;
          false) bad "gatus endpoint $name: last probe DOWN" ;;
          *)     warn "gatus endpoint $name: no results yet" ;;
        esac
      done < <(echo "$statuses" | jq -r '.[] | "\(.key) \(.results[-1].success // "none")"' 2>/dev/null)
    else
      warn "could not read gatus API"
    fi
  else
    warn "jq not installed — skipping gatus endpoint verdicts"
  fi
  ;;

nuc)
  head_ "ZFS"
  if zpool status -x 2>/dev/null | grep -q "all pools are healthy"; then
    ok "zpool healthy"
  else
    bad "zpool not healthy"
    zpool status -x 2>&1 | head -5 | sed 's/^/      /'
  fi
  check "rpool imported" zpool list rpool
  # autoSnapshot only snapshots datasets with com.sun:auto-snapshot=true. With
  # none set, the timer fires nightly and silently takes nothing — so check the
  # property, not just the resulting snapshots.
  snap_datasets=$(zfs get -H -o name,value -t filesystem com.sun:auto-snapshot 2>/dev/null \
    | awk '$2 == "true" { print $1 }')
  if [ -n "$snap_datasets" ]; then
    ok "auto-snapshot enabled on:$(echo " $snap_datasets" | tr '\n' ' ')"
  else
    bad "no dataset has com.sun:auto-snapshot=true — autoSnapshot takes nothing"
  fi
  timer_armed zfs-snapshot-daily.timer
  snaps=$(zfs list -t snapshot -o name -H 2>/dev/null | grep -c 'zfs-auto-snap_daily' || true)
  if [ "${snaps:-0}" -gt 0 ]; then
    ok "daily auto-snapshots present ($snaps)"
  elif [ -n "$snap_datasets" ]; then
    # Property set but nothing taken yet: normal for the first 24h.
    warn "no zfs-auto-snap_daily snapshots yet (timer has not run since enabling)"
  else
    bad "no zfs-auto-snap_daily snapshots — see the property check above"
  fi

  head_ "Network"
  # Report the link, not the module. Either r8169 (in-tree) or r8125 (vendor,
  # shipped via boot.extraModulePackages) may be bound; both are acceptable,
  # so long as the link is up. 1Gb/s is sufficient here — the uplink is 1G —
  # so anything at or above that passes and only a down or slower link is
  # worth flagging. Read from sysfs: ethtool is not in nuc's system path.
  nic_seen=0
  for drvlink in /sys/class/net/*/device/driver; do
    [ -e "$drvlink" ] || continue
    iface=${drvlink%/device/driver}
    iface=${iface##*/}
    drv=$(basename "$(readlink -f "$drvlink")")
    case "$drv" in
      r8125 | r8169) ;;
      *) continue ;;
    esac
    nic_seen=1
    oper=$(cat "/sys/class/net/$iface/operstate" 2>/dev/null)
    speed=$(cat "/sys/class/net/$iface/speed" 2>/dev/null)
    if [ "$oper" != "up" ]; then
      bad "$iface is $oper (driver $drv)"
    elif [ "${speed:-0}" -ge 1000 ] 2>/dev/null; then
      ok "$iface up at ${speed}Mb/s via $drv"
    else
      warn "$iface up at ${speed:--unknown}Mb/s via $drv — below 1Gb/s"
    fi
  done
  if [ "$nic_seen" -eq 0 ]; then
    warn "no Realtek NIC found (expected r8125 or r8169)"
  fi

  head_ "Home Assistant"
  unit_active home-assistant.service
  # HA redirects to /auth or serves the frontend; both prove it is serving.
  got=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 30 http://127.0.0.1:8123/ 2>/dev/null)
  case "$got" in
    200|302) ok "home-assistant HTTP responding ($got)" ;;
    *)       bad "home-assistant HTTP returned ${got:-no response}" ;;
  esac

  # A clean start logs no setup failures; after a version jump this is where
  # integration breakage shows up first.
  if journalctl -u home-assistant.service -b --no-pager 2>/dev/null \
    | grep -qiE 'Setup failed for|Error setting up entry|Unable to prepare setup'; then
    bad "home-assistant logged integration setup failures this boot"
    journalctl -u home-assistant.service -b --no-pager 2>/dev/null \
      | grep -iE 'Setup failed for|Error setting up entry|Unable to prepare setup' \
      | tail -3 | sed 's/^/      /'
  else
    ok "no integration setup failures this boot"
  fi

  head_ "Zigbee dongle"
  # Globs rather than parsing ls: by-id first (stable name), ttyUSB/ACM as a
  # fallback if udev did not produce a by-id link.
  shopt -s nullglob
  zigbee=(/dev/serial/by-id/*)
  [ "${#zigbee[@]}" -eq 0 ] && zigbee=(/dev/ttyUSB* /dev/ttyACM*)
  shopt -u nullglob
  if [ "${#zigbee[@]}" -gt 0 ]; then
    ok "serial device present: ${zigbee[0]}"
  else
    bad "no USB serial device — ZHA cannot reach the Zigbee dongle"
  fi

  head_ "Restic backup (client)"
  timer_armed restic-backups-home-assistant.timer
  last_run_ok restic-backups-home-assistant.service
  ;;

wsl)
  head_ "WSL extras"
  unit_active home-manager-nixos.service
  check "pcscd socket present" test -S /run/pcscd/pcscd.comm
  if ls /dev/hidraw* >/dev/null 2>&1; then
    ok "hidraw present (YubiKey FIDO2 path)"
  else
    warn "no /dev/hidraw* — YubiKey not attached via usbipd"
  fi
  ;;

esac

head_ "Summary"
printf '  passed: %d   failed: %d   warnings: %d\n\n' "$PASS" "$FAIL" "$WARN"
if [ "$FAIL" -gt 0 ]; then
  printf '\033[31mFAILED\033[0m — %d check(s) need attention on %s\n' "$FAIL" "$HOST"
  exit 1
fi
printf '\033[32mOK\033[0m — %s looks healthy\n' "$HOST"
exit 0
