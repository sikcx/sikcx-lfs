#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ $EUID -ne 0 ]] || { echo "Run tests unprivileged." >&2; exit 1; }
command -v sudo >/dev/null 2>&1 || { echo "sudo is required for isolated root-configurator tests." >&2; exit 1; }
mkdir -p "$TMP/bin" "$TMP/etc/pacman.d"
cat > "$TMP/bin/pacman" <<'SH'
#!/usr/bin/env bash
[[ "$1" == "-Q" && "$2" == "cachyos-keyring" ]]
SH
cat > "$TMP/bin/pacman-key" <<'SH'
#!/usr/bin/env bash
case "$1" in
  --list-keys) echo "pub key F3B607488DB35A47" ;;
  --finger) echo "fingerprint F3B607488DB35A47" ;;
  *) exit 2 ;;
esac
SH
cat > "$TMP/bin/comatozze-detect-cpu-tier" <<'SH'
#!/usr/bin/env bash
echo "${COMATOZZE_TEST_CPU_TIER:-x86-64-v3}"
SH
chmod +x "$TMP/bin/"*
CONF="$TMP/etc/pacman.conf"
DROPIN="$TMP/etc/pacman.d/comatozze-cachyos-repos.conf"
MIRRORS="$TMP/etc/pacman.d"
CPU="$TMP/bin/comatozze-detect-cpu-tier"
printf '[options]\nColor\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n\n[extra]\nInclude = /etc/pacman.d/mirrorlist\n' > "$CONF"
printf 'Server = https://example.invalid/$repo/os/$arch\n' > "$MIRRORS/cachyos-v3-mirrorlist"

run_root() {
  sudo env "PATH=$TMP/bin:$PATH" \
    "COMATOZZE_PACMAN_CONF=$CONF" \
    "COMATOZZE_PACMAN_DROPIN=$DROPIN" \
    "COMATOZZE_CACHYOS_MIRRORLIST_DIR=$MIRRORS" \
    "COMATOZZE_CPU_DETECTOR=$CPU" \
    "COMATOZZE_TEST_CPU_TIER=${COMATOZZE_TEST_CPU_TIER:-x86-64-v3}" \
    bash "$ROOT/scripts/configure-cachyos-repos.sh" "$@"
}

run_root enable > "$TMP/enable.log"
grep -qF "Include = $DROPIN" "$CONF"
grep -qF '[cachyos-v3]' "$DROPIN"
compgen -G "$CONF.comatozze-backup.*" >/dev/null
run_root disable > "$TMP/disable.log"
! grep -qF "Include = $DROPIN" "$CONF"
[[ ! -e "$DROPIN" ]]

if COMATOZZE_TEST_CPU_TIER="x86-64 (generic baseline)" run_root enable > "$TMP/generic.log" 2>&1; then
  echo "Generic CPU must not enable an optimized repository." >&2
  exit 1
fi
[[ ! -e "$DROPIN" ]]
! grep -qF "Include = $DROPIN" "$CONF"

echo "CachyOS repository configurator tests passed."
