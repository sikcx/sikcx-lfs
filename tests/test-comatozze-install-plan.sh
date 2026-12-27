#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile \
  "$ROOT/lib/comatozze/installer_plan.py" "$ROOT/bin/comatozze-install-plan"
python "$ROOT/tests/test-comatozze-install-plan.py"
if grep -Eq 'wipefs|mkfs\.|sgdisk|parted|dd if=|sfdisk|partprobe' \
  "$ROOT/lib/comatozze/installer_plan.py" "$ROOT/bin/comatozze-install-plan"; then
  echo "Install planner must remain read-only." >&2
  exit 1
fi
echo "Comatozze install-plan safety checks passed."
