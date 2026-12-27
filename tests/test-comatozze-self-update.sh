#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
UPDATER="$ROOT/scripts/update-comatozze.sh"
CLI="$ROOT/bin/comatozze"
bash -n "$UPDATER"
bash -n "$CLI"
bash "$UPDATER" --help | grep -q 'comatozze self-update --check'
bash "$UPDATER" --help | grep -q 'cachyos-inspired'
grep -q 'git .*clone' "$UPDATER"
grep -q 'COMATOZZE-SELF-UPDATE' "$UPDATER"
grep -q '/usr/share/comatozze/version' "$UPDATER"
grep -q 'self-update' "$CLI"
echo "Comatozze self-update tests passed"
