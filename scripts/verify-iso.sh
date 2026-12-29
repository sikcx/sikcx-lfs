#!/usr/bin/env bash
set -Eeuo pipefail
usage() { echo "Usage: $0 /path/to/comatozze-os.iso" >&2; exit 2; }
[[ $# -eq 1 ]] || usage
ISO="$1"
[[ -f "$ISO" && -r "$ISO" ]] || { echo "ERROR: ISO is missing or unreadable: $ISO" >&2; exit 1; }
[[ -s "$ISO" ]] || { echo "ERROR: ISO is empty: $ISO" >&2; exit 1; }
command -v file >/dev/null 2>&1 || { echo "ERROR: file is required." >&2; exit 1; }
command -v sha256sum >/dev/null 2>&1 || { echo "ERROR: sha256sum is required." >&2; exit 1; }
printf '%s\n' "== Artifact =="; file -- "$ISO"; du -h -- "$ISO"
printf '\n%s\n' "== SHA-256 =="; sha256sum -- "$ISO"
if command -v xorriso >/dev/null 2>&1; then
  printf '\n%s\n' "== El Torito boot metadata =="
  xorriso -indev "$ISO" -report_el_torito plain
else
  printf '\nxorriso not installed; skipped boot-catalog inspection.\n'
fi
printf '\nArtifact inspection completed. This does not replace a VM boot test.\n'
