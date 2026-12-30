#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export LOG="$tmp/log"
rev=abc123
# Export mocks into the deploy subprocess. Never contact GitHub or production.
hostname() { echo wsl; }
git() {
  case $1 in
  rev-parse) echo "$rev" ;;
  ls-remote)
    printf '%s\trefs/heads/main\n' "$main"
    if [[ -n $promoted ]]; then
      printf '%s\trefs/heads/deploy\n' "$promoted"
    fi
    ;;
  *) return 1 ;;
  esac
}
ssh() { HOST=$3 bash -c "$4"; }
sudo() { HOST=wsl "$@"; }
nixos-rebuild() {
  [[ $* == "switch --flake github:philipp-weiss/nix_config/$rev#$HOST" ]] || return 2
  echo "$HOST" >>"$LOG"
  [[ $fail != "$HOST" ]]
}
nix() {
  [[ $* == "run github:philipp-weiss/nix_config/$rev#healthcheck" ]] || return 2
  echo "$HOST-check" >>"$LOG"
  [[ $fail != "$HOST-check" ]]
}
export -f hostname git ssh sudo nixos-rebuild nix
export rev main promoted fail
run_case() {
  local expected=$1 order=$2 status=0
  shift 2
  : >"$LOG"
  ./deploy "$@" || status=$?
  [[ $status == "$expected" && $(paste -sd ' ' "$LOG") == "$order" ]]
}
main=$rev
promoted=
fail=
run_case 1 ""
promoted=older
run_case 1 ""
promoted=$rev
main=newer
run_case 1 ""
main=$rev
run_case 0 "" --preview
run_case 2 "" unknown
run_case 0 "nuc nuc-check bastion bastion-check wsl wsl-check"
run_case 0 "nuc nuc-check wsl wsl-check" wsl nuc
fail=nuc-check
run_case 1 "nuc nuc-check"
fail=bastion
run_case 1 "nuc nuc-check bastion"
