#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-gaming"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -f "$APP" ]]
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for marker in "Gaming Center" "steamapps" "appmanifest_" "Lutris" "Heroic" "GameMode" "MangoHud" "Gamescope" "graphics_devices" "intel_gpu_status" "proton_installations" "PROTON_ROOTS" "Protontricks" "GT max frequency" "RC6 residency" "read-only" "4 Xe-cores" "1.9 GHz" "DirectX 12.2" "DirectX 9/10/11" "DXVK" "no separate Arch dxvk package" "VKD3D-Proton"; do grep -Fq "$marker" "$APP"; done
if grep -Eq 'subprocess\.(run|Popen|call)|os\.(system|kill|remove|unlink)|write_text|sudo|pacman[[:space:]]+-S' "$APP"; then
  echo "Gaming Center must remain read-only." >&2; exit 1
fi
echo "Comatozze Gaming Center checks passed."
