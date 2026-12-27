#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-recovery"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT
[[ -x "$APP" ]] || { echo "Recovery Center must be executable." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for marker in "Choose backup location" "Catalog all" "Verify selected" "Inspect contents" "Stage restore" "comatozze-migrate"; do
  grep -q "$marker" "$APP" || { echo "Missing Recovery Center feature: $marker" >&2; exit 1; }
done
grep -q 'is_symlink' "$APP"
grep -q 'comatozze-migration-' "$APP"
grep -q 'does not merge or overwrite files' "$APP"
echo "Comatozze Recovery Center checks passed."
