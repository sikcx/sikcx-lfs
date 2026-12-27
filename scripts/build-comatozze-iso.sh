#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/out"
PROFILE="$OUT/profile"
WORK="$OUT/work"
ISO_DIR="$OUT/iso"
SKIP_PACKAGE_CHECK=0
REFRESH_PROFILE=0

usage() {
  cat <<'USAGE'
Usage: bash scripts/build-comatozze-iso.sh [--skip-package-check] [--refresh-profile]

Prepares and builds the Comatozze OS Archiso image.
Runs as a normal user; sudo is used only for mkarchiso.
The build never partitions, formats, or installs to the host.
--refresh-profile preserves the old profile as a timestamped backup, then regenerates it.
USAGE
}

for arg in "$@"; do
  case "$arg" in
    --skip-package-check) SKIP_PACKAGE_CHECK=1 ;;
    --refresh-profile) REFRESH_PROFILE=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ $EUID -ne 0 ]] || fail "Run this script as your normal user, not root."
for cmd in git sudo mkarchiso pacman sha256sum; do
  command -v "$cmd" >/dev/null 2>&1 || fail "Required command is missing: $cmd"
done

printf '%s\n' "== Comatozze OS ISO build =="
bash "$ROOT/scripts/check-arch-host.sh"
bash "$ROOT/scripts/validate-arch-profile.sh"

if (( SKIP_PACKAGE_CHECK )); then
  echo "WARNING: Skipping package resolution because --skip-package-check was requested."
else
  bash "$ROOT/scripts/check-package-resolution.sh"
fi

if [[ -d "$PROFILE" && $REFRESH_PROFILE -eq 1 ]]; then
  backup="$PROFILE.backup.$(date -u +%Y%m%dT%H%M%SZ)"
  mv -- "$PROFILE" "$backup"
  echo "Preserved previous profile at: $backup"
fi

if [[ -d "$PROFILE" ]]; then
  echo "Using existing profile after audit: $PROFILE"
  bash "$ROOT/scripts/audit-archiso-profile.sh" "$PROFILE"
else
  bash "$ROOT/scripts/create-archiso-profile.sh"
  bash "$ROOT/scripts/audit-archiso-profile.sh" "$PROFILE"
fi

mkdir -p "$WORK" "$ISO_DIR"
echo
echo "Starting Archiso build. sudo may ask for your password."
sudo -v
sudo mkarchiso -v -w "$WORK" -o "$ISO_DIR" "$PROFILE"

latest="$(find "$ISO_DIR" -maxdepth 1 -type f -name '*.iso' -printf '%T@ %p\n' | sort -nr | head -n 1)"
[[ -n "$latest" ]] || fail "mkarchiso returned without an ISO in $ISO_DIR"
read -r _ ISO <<< "$latest"
[[ -s "$ISO" ]] || fail "ISO output is empty: $ISO"

bash "$ROOT/scripts/verify-iso.sh" "$ISO"
sha256sum -- "$ISO" > "$ISO.sha256"
MANIFEST="$ISO.manifest.$(date -u +%Y%m%dT%H%M%SZ).json"
bash "$ROOT/scripts/create-release-manifest.sh" "$ISO" "$MANIFEST"

printf '\n%s\n' "== Build complete =="
printf 'ISO:      %s\n' "$ISO"
printf 'SHA-256:  %s\n' "$ISO.sha256"
printf 'Manifest: %s\n' "$MANIFEST"
echo "This is a build artifact, not a boot-test result. Test it in a disposable VM before installation."
