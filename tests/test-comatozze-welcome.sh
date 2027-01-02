#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-welcome"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -x "$APP" ]] || { echo "Welcome app must be executable." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
grep -q 'Welcome to Comatozze OS' "$APP"
grep -q 'comatozze-installer' "$APP"
grep -q 'comatozze-center' "$APP"
grep -q 'comatozze-recovery' "$APP"
grep -q 'DEVELOPMENT BUILD' "$APP"
echo "Comatozze welcome app checks passed."

if grep -q 'hands off to upstream Archinstall' "$APP"; then
  echo "Welcome hub contains an obsolete installer description." >&2
  exit 1
fi
