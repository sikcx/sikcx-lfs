#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
launcher="$ROOT/build/run-backup-center.sh"
[[ -x "$launcher" ]]
grep -q pacman "$launcher"
grep -q python-gobject "$launcher"
grep -q "ROOT/bin/comatozze-migrate" "$launcher"
grep -q "def _read_backup_output" "$ROOT/bin/comatozze-backup"
grep -q "threading.Thread" "$ROOT/bin/comatozze-backup"
grep -q "same filesystem" "$ROOT/bin/comatozze-backup"
grep -q "post-creation integrity verification" "$ROOT/bin/comatozze-migrate"
bash -n "$launcher" "$ROOT/bin/comatozze-migrate"
python3 -m py_compile "$ROOT/bin/comatozze-backup"
echo "Comatozze backup launcher and safety checks passed."
