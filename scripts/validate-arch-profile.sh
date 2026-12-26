#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGES="$ROOT/iso/packages.x86_64"
PREPARE="$ROOT/scripts/create-archiso-profile.sh"

fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

[[ -s "$PACKAGES" ]] || fail "Missing or empty package list: $PACKAGES"
[[ -x "$PREPARE" || -f "$PREPARE" ]] || fail "Missing profile preparation script"

bash -n "$PREPARE" || fail "Profile preparation script has invalid Bash syntax"

if grep -Ev '^[[:space:]]*(#.*)?$' "$PACKAGES" | grep -Ev '^[a-zA-Z0-9@._+-]+$' >/dev/null; then
  fail "Package list contains an invalid line; use one package name per line"
fi

duplicates="$(grep -Ev '^[[:space:]]*(#.*)?$' "$PACKAGES" | sort | uniq -d || true)"
[[ -z "$duplicates" ]] || fail "Duplicate package entries: $duplicates"

for required in base linux linux-firmware networkmanager plasma-desktop sddm; do
  grep -Fxq "$required" "$PACKAGES" || fail "Required live-image package missing: $required"
done

echo "Archiso package list and preparation script passed static checks."
echo "This is not a package-resolution, ISO-build, or boot test."
