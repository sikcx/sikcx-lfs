#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGES="$ROOT/iso/packages.x86_64"
PREPARE="$ROOT/scripts/create-archiso-profile.sh"
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ -s "$PACKAGES" ]] || fail "Missing or empty package list: $PACKAGES"
[[ -f "$PREPARE" ]] || fail "Missing profile preparation script"
for script in "$ROOT"/scripts/*.sh "$ROOT"/bin/goon-pkg "$ROOT"/bin/goon-deb "$ROOT"/bin/goonctl "$ROOT"/bin/goon-cachyos "$ROOT"/bin/goon-detect-cpu-tier "$ROOT"/bin/goon-migrate; do
  [[ -f "$script" ]] && bash -n "$script" || fail "Invalid shell syntax: $script"
done
if grep -Ev '^[[:space:]]*(#.*)?$' "$PACKAGES" | grep -Ev '^[a-zA-Z0-9@._+-]+$' >/dev/null; then
  fail "Package list contains an invalid line; use one package name per line"
fi
duplicates="$(grep -Ev '^[[:space:]]*(#.*)?$' "$PACKAGES" | sort | uniq -d || true)"
[[ -z "$duplicates" ]] || fail "Duplicate package entries: $duplicates"
for required in base linux linux-lts linux-firmware networkmanager plasma-desktop sddm base-devel python python-gobject gtk4 podman archinstall rsync; do
  grep -Fxq "$required" "$PACKAGES" || fail "Required live-image package missing: $required"
done
echo "Archiso package list and Comatozze OS utility scripts passed static checks."
echo "This is not a package-resolution, ISO-build, or boot test."
