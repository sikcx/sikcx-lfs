#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-center"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -x "$APP" ]] || { echo "Control Center must be executable." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python3 -m py_compile "$APP"
for feature in "refresh_health" "comatozze-doctor" "copy_output" "filter_actions" "threading.Thread" "GLib.idle_add" "Gtk.FlowBox" "refresh_metrics" "/proc/meminfo" "disk_usage" "Recovery Center" "Update Center"; do
  grep -Fq "$feature" "$APP" || { echo "Missing Control Center feature: $feature" >&2; exit 1; }
done
if grep -Eq 'shell=True|os\.system\(' "$APP"; then
  echo "Control Center must not execute shell command strings." >&2
  exit 1
fi
echo "Comatozze Control Center checks passed."
