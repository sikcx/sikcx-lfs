#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ $EUID -ne 0 ]] || { echo "Run tests unprivileged." >&2; exit 1; }
mkdir -p "$TMP/bin"
export COMATOZZE_TEST_LOG="$TMP/commands.log"
cat > "$TMP/bin/pacman" <<'SH'
#!/usr/bin/env bash
printf 'pacman %s\n' "$*" >> "$COMATOZZE_TEST_LOG"
SH
cat > "$TMP/bin/sudo" <<'SH'
#!/usr/bin/env bash
printf 'sudo %s\n' "$*" >> "$COMATOZZE_TEST_LOG"
exec "$@"
SH
cat > "$TMP/bin/powerprofilesctl" <<'SH'
#!/usr/bin/env bash
printf 'powerprofilesctl %s\n' "$*" >> "$COMATOZZE_TEST_LOG"
SH
chmod +x "$TMP/bin/"*
export PATH="$TMP/bin:$PATH"

bash "$ROOT/bin/comatozze-pkg" help >/dev/null
bash "$ROOT/bin/comatozze-pkg" search plasma >/dev/null
bash "$ROOT/bin/comatozze-pkg" info bash >/dev/null
bash "$ROOT/bin/comatozze-pkg" install bash >/dev/null
bash "$ROOT/bin/comatozze-pkg" update >/dev/null
grep -q 'pacman -S --needed -- bash' "$COMATOZZE_TEST_LOG"
grep -q 'pacman -Syu' "$COMATOZZE_TEST_LOG"

bash "$ROOT/bin/comatozze-deb" help >/dev/null
tier="$(bash "$ROOT/bin/comatozze-detect-cpu-tier")"
case "$tier" in
  "x86-64"|"x86-64 (generic baseline)"|"x86-64-v3"|"x86-64-v4"|"generic (non-x86_64)"|"x86-64 (feature data unavailable; use generic packages)") ;;
  *) echo "Unexpected CPU tier: $tier" >&2; exit 1 ;;
esac
bash "$ROOT/bin/comatozzectl" performance set balanced >/dev/null
grep -q 'powerprofilesctl set balanced' "$COMATOZZE_TEST_LOG"

for script in "$ROOT"/bin/comatozze-pkg "$ROOT"/bin/comatozze-deb "$ROOT"/bin/comatozzectl "$ROOT"/bin/comatozze-cachyos "$ROOT"/bin/comatozze-detect-cpu-tier "$ROOT"/scripts/*.sh "$ROOT"/tests/*.sh; do
  bash -n "$script"
done
python -m py_compile "$ROOT/bin/comatozze-center"
echo "Comatozze OS tool tests passed."
