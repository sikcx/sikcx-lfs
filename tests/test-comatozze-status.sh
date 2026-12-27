#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/home"
cat > "$TMP/bin/pacman" <<'MOCK'
#!/usr/bin/env bash
if [[ "${1:-}" == "-Q" ]]; then printf 'comatozze-test 1.0\n'; fi
MOCK
cat > "$TMP/bin/bootctl" <<'MOCK'
#!/usr/bin/env bash
printf 'Test boot manager status\n'
MOCK
chmod +x "$TMP/bin/"*
export PATH="$TMP/bin:$PATH" HOME="$TMP/home"
bash "$ROOT/bin/comatozze" status > "$TMP/status.txt"
grep -q 'COMATOZZE OS — SYSTEM STATUS' "$TMP/status.txt"
grep -q 'HARDWARE' "$TMP/status.txt"
grep -q 'STORAGE' "$TMP/status.txt"
bash "$ROOT/bin/comatozze" support-bundle "$TMP/report.txt"
[[ -f "$TMP/report.txt" ]]
[[ "$(stat -c '%a' "$TMP/report.txt")" == "600" ]]
grep -q 'COMATOZZE OS SUPPORT REPORT' "$TMP/report.txt"
grep -q 'comatozze-test 1.0' "$TMP/report.txt"
grep -q 'Privacy:' "$TMP/report.txt"
if bash "$ROOT/bin/comatozze" status unexpected >/dev/null 2>&1; then
  echo "status accepted an invalid argument" >&2
  exit 1
fi
echo "Comatozze OS status and support-bundle tests passed."
