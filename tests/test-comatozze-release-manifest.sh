#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
ISO="$TMP/comatozze-test.iso"; MANIFEST="$TMP/release.json"
printf 'test ISO payload\n' > "$ISO"
COMATOZZE_VERSION=0.1.0-test COMATOZZE_CHANNEL=nightly bash "$ROOT/scripts/create-release-manifest.sh" "$ISO" "$MANIFEST"
bash "$ROOT/scripts/verify-release-manifest.sh" "$MANIFEST" --allow-unsigned
if COMATOZZE_CHANNEL=invalid bash "$ROOT/scripts/create-release-manifest.sh" "$ISO" "$TMP/invalid.json" >/dev/null 2>&1; then echo "Invalid channel unexpectedly accepted" >&2; exit 1; fi
printf 'tamper' >> "$ISO"
if bash "$ROOT/scripts/verify-release-manifest.sh" "$MANIFEST" --allow-unsigned >/dev/null 2>&1; then echo "Tampered artifact unexpectedly verified" >&2; exit 1; fi
echo "Comatozze release manifest tests passed"
