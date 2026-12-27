#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-software"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -f "$APP" ]]
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for marker in "Software Center" "pacman" "PACKAGE =" "OK_CANCEL" "comatozze-pkg" "no AUR build execution"; do
  grep -Fq "$marker" "$APP"
done
if grep -Eq 'shell=True|os\.(system|popen)|sudo pacman|makepkg|aur-install' "$APP"; then
  echo "Software Center must not execute shell strings, elevate itself, or build AUR packages." >&2
  exit 1
fi
echo "Comatozze Software Center checks passed."
