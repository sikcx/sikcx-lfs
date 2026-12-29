#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGES="${1:-$ROOT/iso/packages.x86_64}"
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ $EUID -ne 0 ]] || fail "Run as a normal user; root is not needed."
command -v pacman >/dev/null 2>&1 || fail "pacman is unavailable; run on an Arch/CachyOS build host."
[[ -r "$PACKAGES" ]] || fail "Cannot read package list: $PACKAGES"
printf 'Checking names against cached pacman sync databases. No refresh or installation will occur.\n\n'
checked=0; missing=0
while IFS= read -r package || [[ -n "$package" ]]; do
  package="${package%%#*}"
  package="${package//[[:space:]]/}"
  [[ -n "$package" ]] || continue
  ((checked += 1))
  if pacman -Si "$package" >/dev/null 2>&1; then
    printf 'OK      %s\n' "$package"
  else
    printf 'MISSING %s\n' "$package"
    ((missing += 1))
  fi
done < "$PACKAGES"
printf '\nChecked: %d | Missing/unavailable: %d\n' "$checked" "$missing"
if (( missing > 0 )); then
  printf 'Check unavailable names and sync-database freshness; this script did not run pacman -Sy.\n' >&2
  exit 1
fi
printf 'All listed names resolve in the local sync databases.\n'
