#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
bash -n "$ROOT/bin/comatozze-doctor"
bash "$ROOT/bin/comatozze-doctor" --help | grep -q 'read-only system health report'
json="$(bash "$ROOT/bin/comatozze-doctor" --json || true)"
python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["checks"]; assert set(d["summary"]) == {"ok","warnings","failures"}' <<<"$json"
for check in boot-mode root-filesystem zram memory-pressure; do
  grep -q "report .* $check " "$ROOT/bin/comatozze-doctor"
done
if bash "$ROOT/bin/comatozze-doctor" --not-a-real-option >/dev/null 2>&1; then
  echo "doctor accepted an invalid option" >&2
  exit 1
fi
echo "Comatozze doctor tests passed"
