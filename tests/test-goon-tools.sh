#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ $EUID -ne 0 ]] || { echo "Run tests unprivileged." >&2; exit 1; }
mkdir -p "$TMP/bin"
export GOON_TEST_LOG="$TMP/commands.log"
cat > "$TMP/bin/pacman" <<'SH'
#!/usr/bin/env bash
printf 'pacman %s\n' "$*" >> "$GOON_TEST_LOG"
SH
cat > "$TMP/bin/sudo" <<'SH'
#!/usr/bin/env bash
printf 'sudo %s\n' "$*" >> "$GOON_TEST_LOG"
exec "$@"
SH
cat > "$TMP/bin/powerprofilesctl" <<'SH'
#!/usr/bin/env bash
printf 'powerprofilesctl %s\n' "$*" >> "$GOON_TEST_LOG"
SH
chmod +x "$TMP/bin/"*
export PATH="$TMP/bin:$PATH"

bash "$ROOT/bin/goon-pkg" help >/dev/null
bash "$ROOT/bin/goon-pkg" search plasma >/dev/null
bash "$ROOT/bin/goon-pkg" info bash >/dev/null
bash "$ROOT/bin/goon-pkg" install bash >/dev/null
bash "$ROOT/bin/goon-pkg" update >/dev/null
grep -q 'pacman -S --needed -- bash' "$GOON_TEST_LOG"
grep -q 'pacman -Syu' "$GOON_TEST_LOG"

bash "$ROOT/bin/goon-deb" help >/dev/null
tier="$(bash "$ROOT/bin/goon-detect-cpu-tier")"
case "$tier" in
  "x86-64"|"x86-64 (generic baseline)"|"x86-64-v3"|"x86-64-v4"|"generic (non-x86_64)"|"x86-64 (feature data unavailable; use generic packages)") ;;
  *) echo "Unexpected CPU tier: $tier" >&2; exit 1 ;;
esac
bash "$ROOT/bin/goonctl" performance set balanced >/dev/null
grep -q 'powerprofilesctl set balanced' "$GOON_TEST_LOG"

for script in "$ROOT"/bin/goon-pkg "$ROOT"/bin/goon-deb "$ROOT"/bin/goonctl "$ROOT"/bin/goon-cachyos "$ROOT"/bin/goon-detect-cpu-tier "$ROOT"/scripts/*.sh "$ROOT"/tests/*.sh; do
  bash -n "$script"
done
python -m py_compile "$ROOT/bin/goon-center"
echo "Comatozze OS tool tests passed."
