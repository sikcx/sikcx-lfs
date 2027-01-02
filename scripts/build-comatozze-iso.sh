#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/out"
PROFILE="$OUT/profile"
WORK="$OUT/work"
ISO_DIR="$OUT/iso"
SKIP_PACKAGE_CHECK=0
REFRESH_PROFILE=0
CLEAN_BUILD=0

usage() {
  cat <<'USAGE'
Usage: bash scripts/build-comatozze-iso.sh [--skip-package-check] [--refresh-profile] [--clean-build]

Prepares and builds the Comatozze OS Archiso image.
Runs as a normal user; sudo is used only for mkarchiso.
The build never partitions, formats, or installs to the host.
--refresh-profile preserves the old profile as a timestamped backup, then regenerates it.
--clean-build deletes the previous Archiso work directory and stale work.backup* directories. Existing ISO output is kept until a fresh ISO passes verification.
USAGE
}

for arg in "$@"; do
  case "$arg" in
    --skip-package-check) SKIP_PACKAGE_CHECK=1 ;;
    --refresh-profile) REFRESH_PROFILE=1 ;;
    --clean-build) CLEAN_BUILD=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ $EUID -ne 0 ]] || fail "Run this script as your normal user, not root."
[[ ! -L "$OUT" ]] || fail "Refusing a symlinked build output directory: $OUT"
[[ ! -L "$PROFILE" ]] || fail "Refusing a symlinked Archiso profile: $PROFILE"
for path in "$WORK" "$ISO_DIR"; do [[ ! -L "$path" ]] || fail "Refusing symlinked build directory: $path"; done
for cmd in git sudo mkarchiso pacman sha256sum python3; do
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

if (( CLEAN_BUILD )); then
  # Remove only generated Archiso work directories. Never touch mounted paths,
  # symlinks, the profile, or the last known ISO.
  while IFS= read -r -d '' backup; do
    [[ -d "$backup" && ! -L "$backup" ]] || fail "Refusing unsafe work backup: $backup"
    if findmnt -rn -o TARGET | grep -Fq -- "$backup"; then
      fail "A work backup is mounted; unmount it before cleaning: $backup"
    fi
    sudo rm -rf -- "$backup"
    echo "Removed stale Archiso work backup: $backup"
  done < <(find "$OUT" -mindepth 1 -maxdepth 1 -type d -name 'work.backup*' -print0)

  if [[ -e "$WORK" ]]; then
    [[ -d "$WORK" && ! -L "$WORK" ]] || fail "Refusing unsafe clean-build path: $WORK"
    if findmnt -rn -o TARGET | grep -Fq -- "$WORK"; then
      fail "The Archiso work directory or one of its submounts is mounted; unmount it before cleaning: $WORK"
    fi
    sudo rm -rf -- "$WORK"
  fi
  mkdir -p "$WORK"
fi

if [[ -d "$PROFILE" && $REFRESH_PROFILE -eq 1 ]]; then
  backup="$PROFILE.backup.$(date -u +%Y%m%dT%H%M%SZ)"
  [[ ! -e "$backup" && ! -L "$backup" ]] || fail "Profile backup path already exists: $backup"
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
build_started="$(date +%s.%N)"
sudo mkarchiso -v -w "$WORK" -o "$ISO_DIR" "$PROFILE"

# Only accept a regular ISO created or refreshed by this build. Never silently
# report an old artifact as the result of a successful no-op build.
mapfile -d '' -t fresh_isos < <(python3 - "$ISO_DIR" "$build_started" <<'PY'
import os, pathlib, sys
folder = pathlib.Path(sys.argv[1])
started = float(sys.argv[2])
candidates = [p for p in folder.iterdir() if p.is_file() and p.suffix == ".iso"
              and not p.is_symlink() and p.stat().st_mtime >= started]
for path in sorted(candidates, key=lambda item: item.stat().st_mtime):
    sys.stdout.buffer.write(os.fsencode(path) + b"\0")
PY
)
(( ${#fresh_isos[@]} > 0 )) || fail "mkarchiso did not create or refresh an ISO during this build."
ISO="${fresh_isos[-1]}"
[[ -f "$ISO" && ! -L "$ISO" && -s "$ISO" ]] || fail "ISO output is missing, symlinked, or empty: $ISO"

bash "$ROOT/scripts/verify-iso.sh" "$ISO"
# A rebuild intentionally reuses the ISO filename. Refresh its checksum
# atomically after the new ISO has passed verification; never leave a stale
# checksum blocking the next build or describing the previous image.
if [[ -e "$ISO.sha256" || -L "$ISO.sha256" ]]; then
  [[ -f "$ISO.sha256" && ! -L "$ISO.sha256" ]] || fail "Refusing unsafe checksum destination: $ISO.sha256"
fi
checksum_tmp="$(mktemp "$ISO.sha256.tmp.XXXXXX")"
trap 'rm -f -- "$checksum_tmp"' EXIT
(cd -- "$(dirname -- "$ISO")" && sha256sum -- "$(basename -- "$ISO")") > "$checksum_tmp"
mv -f -- "$checksum_tmp" "$ISO.sha256"
trap - EXIT
MANIFEST="$ISO.manifest.$(date -u +%Y%m%dT%H%M%SZ).json"
bash "$ROOT/scripts/create-release-manifest.sh" "$ISO" "$MANIFEST"

printf '\n%s\n' "== Build complete =="
printf 'ISO:      %s\n' "$ISO"
printf 'SHA-256:  %s\n' "$ISO.sha256"
printf 'Manifest: %s\n' "$MANIFEST"
echo "This is a build artifact, not a boot-test result. Test it in a disposable VM before installation."
