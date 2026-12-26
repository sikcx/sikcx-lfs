#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE="${1:-$ROOT/out/profile}"
PACKAGES="$ROOT/iso/packages.x86_64"
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ $EUID -ne 0 ]] || fail "Run as a normal user."
[[ -d "$PROFILE" ]] || fail "Profile directory not found: $PROFILE"
for required in profiledef.sh pacman.conf packages.x86_64 airootfs; do
  [[ -e "$PROFILE/$required" ]] || fail "Missing profile component: $required"
done
bash -n "$PROFILE/profiledef.sh" || fail "profiledef.sh has invalid Bash syntax"
cmp -s "$PACKAGES" "$PROFILE/packages.x86_64" || fail "Profile package list differs from iso/packages.x86_64; regenerate or review it."
printf 'Profile structure, shell syntax, and package-list copy passed.\n'
printf 'This audit does not resolve packages, build an ISO, or test bootability.\n'
