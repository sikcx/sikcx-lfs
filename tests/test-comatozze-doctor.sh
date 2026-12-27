#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
bash -n "$ROOT/bin/goon-doctor"
bash "$ROOT/bin/goon-doctor" --help | grep -q 'read-only system health report'
if bash "$ROOT/bin/goon-doctor" --not-a-real-option >/dev/null 2>&1; then
  echo "doctor accepted an invalid option" >&2
  exit 1
fi
echo "Comatozze doctor tests passed"
