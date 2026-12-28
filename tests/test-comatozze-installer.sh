#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
APP="$ROOT/bin/comatozze-installer"
[[ -x "$APP" ]] || { echo "Comatozze installer must be executable." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
python "$ROOT/tests/test-comatozze-install-plan.py"
grep -q 'class Installer(Gtk.Application)' "$APP"
grep -q 'build_plan(self.payload' "$APP"
grep -q 'Review installation plan' "$APP"
grep -q 'Generate dry-run blueprint' "$APP"
grep -q 'No disk operations were performed' "$APP"
grep -q 'DEVELOPMENT BUILD' "$APP"
if grep -Eq 'archinstall|wipefs|mkfs\.|sgdisk|parted|dd if=|sfdisk|partprobe|safe_process\.Popen' "$APP"; then
  echo "Installer GUI must not launch an external installer or perform disk operations." >&2
  exit 1
fi
echo "Comatozze graphical installer planning UI checks passed."

grep -q 'FSTYPE,MOUNTPOINTS' "$APP"
grep -q 'verify_review(self.plan, fresh_payload' "$APP"
grep -q 'review_entry.get_text()' "$APP"
grep -q 'review_phrase(self.plan)' "$APP"
