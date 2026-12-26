#!/usr/bin/env bash
set -Eeuo pipefail
[[ $# -ge 1 && $# -le 2 ]] || {
  echo "Usage: $0 /path/to/goon-os.iso [manifest-path]" >&2
  exit 2
}
ISO="$1"
[[ -f "$ISO" && -r "$ISO" && -s "$ISO" ]] || {
  echo "ERROR: ISO must be an existing, readable, non-empty regular file." >&2
  exit 1
}
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${2:-$ISO.manifest.txt}"
[[ ! -e "$OUT" ]] || {
  echo "ERROR: Refusing to overwrite existing manifest: $OUT" >&2
  exit 1
}
command -v sha256sum >/dev/null 2>&1 || { echo "ERROR: sha256sum is required." >&2; exit 1; }
command -v file >/dev/null 2>&1 || { echo "ERROR: file is required." >&2; exit 1; }
TMP="$(mktemp "${OUT}.tmp.XXXXXX")"
trap 'rm -f "$TMP"' EXIT
{
  printf 'Goon OS release artifact manifest\n'
  printf 'Created UTC: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  if git -C "$ROOT" rev-parse --verify HEAD >/dev/null 2>&1; then
    printf 'Source commit: %s\n' "$(git -C "$ROOT" rev-parse HEAD)"
  else
    printf 'Source commit: unknown\n'
  fi
  printf 'Artifact: %s\n' "$(basename -- "$ISO")"
  printf 'Size bytes: %s\n' "$(stat -c '%s' -- "$ISO")"
  printf 'File type: %s\n' "$(file -b -- "$ISO")"
  printf 'SHA-256: %s\n' "$(sha256sum -- "$ISO" | awk '{print $1}')"
} > "$TMP"
mv -- "$TMP" "$OUT"
trap - EXIT
printf 'Wrote release manifest: %s\n' "$OUT"
