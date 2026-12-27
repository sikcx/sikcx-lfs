#!/usr/bin/env bash
set -Eeuo pipefail

CONF="${GOON_PACMAN_CONF:-/etc/pacman.conf}"
DROPIN="${GOON_PACMAN_DROPIN:-/etc/pacman.d/goon-cachyos-repos.conf}"
MIRRORLIST_DIR="${GOON_CACHYOS_MIRRORLIST_DIR:-/etc/pacman.d}"
CPU_DETECTOR="${GOON_CPU_DETECTOR:-/usr/local/bin/goon-detect-cpu-tier}"
KEY="F3B607488DB35A47"
INCLUDE_LINE="Include = $DROPIN"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'EOF'
Usage:
  configure-cachyos-repos.sh enable
  configure-cachyos-repos.sh disable

Enable adds only CPU-matched CachyOS v3/v4 repositories. It does not install
keys, download packages, replace pacman, refresh databases, or migrate packages.
Prerequisites: install and review the official CachyOS keyring and matching
mirrorlist package before enabling this optional configuration.
EOF
}

[[ $EUID -eq 0 ]] || die "Run through sudo after reviewing official CachyOS repository instructions."
cmd="${1:-help}"
[[ $# -gt 0 ]] && shift || true
[[ $# -eq 0 ]] || die "Unexpected extra arguments."
[[ -r "$CONF" ]] || die "Cannot read $CONF"

backup() {
  local dest="$CONF.goon-backup.$(date +%Y%m%d%H%M%S).$$"
  cp -a -- "$CONF" "$dest"
  printf 'Backup: %s\n' "$dest"
}

case "$cmd" in
  enable)
    [[ ! -e "$DROPIN" ]] || die "Goon CachyOS repository drop-in already exists; inspect it before changing anything."
    command -v pacman-key >/dev/null 2>&1 || die "pacman-key is unavailable."
    command -v pacman >/dev/null 2>&1 || die "pacman is unavailable."
    [[ -x "$CPU_DETECTOR" ]] || die "CPU detector is unavailable: $CPU_DETECTOR"
    tier="$("$CPU_DETECTOR" 2>/dev/null || true)"
    case "$tier" in
      x86-64-v3)
        mirror="$MIRRORLIST_DIR/cachyos-v3-mirrorlist"
        repos=$'[cachyos-v3]\nInclude = '"$mirror"$'\n\n[cachyos-core-v3]\nInclude = '"$mirror"$'\n\n[cachyos-extra-v3]\nInclude = '"$mirror"
        ;;
      x86-64-v4)
        mirror="$MIRRORLIST_DIR/cachyos-v4-mirrorlist"
        repos=$'[cachyos-v4]\nInclude = '"$mirror"$'\n\n[cachyos-core-v4]\nInclude = '"$mirror"$'\n\n[cachyos-extra-v4]\nInclude = '"$mirror"
        ;;
      *)
        die "CPU tier is '$tier'. Keep generic Arch repositories; no optimized CachyOS repo will be enabled."
        ;;
    esac

    pacman -Q cachyos-keyring >/dev/null 2>&1 || die "cachyos-keyring is not installed. Follow official CachyOS keyring instructions first."
    [[ -r "$mirror" ]] || die "Required mirrorlist is missing: $mirror"
    key_listing="$(pacman-key --list-keys "$KEY" 2>/dev/null || true)"
    [[ -n "$key_listing" ]] || die "CachyOS signing key $KEY is missing from pacman-key."
    echo "CachyOS signing key details (compare this fingerprint with official documentation):"
    pacman-key --finger "$KEY"

    grep -qE '^[[:space:]]*\[core\][[:space:]]*$' "$CONF" || die "Could not find [core] in pacman.conf; refusing to guess insertion point."
    if grep -qF "$INCLUDE_LINE" "$CONF"; then
      die "The Goon-managed include already exists in pacman.conf."
    fi
    for section in cachyos-v3 cachyos-core-v3 cachyos-extra-v3 cachyos-v4 cachyos-core-v4 cachyos-extra-v4; do
      if grep -qE "^[[:space:]]*\\[$section\\][[:space:]]*$" "$CONF"; then
        die "Repository section [$section] already exists in pacman.conf."
      fi
    done

    tmp_dropin="$(mktemp)"
    tmp_conf="$(mktemp)"
    trap 'rm -f "$tmp_dropin" "$tmp_conf"' EXIT
    {
      printf '# Managed by Goon OS. Review /usr/local/lib/goon-os/configure-cachyos-repos.sh\n'
      printf '%s\n' "$repos"
    } > "$tmp_dropin"
    awk -v include_line="$INCLUDE_LINE" '
      /^[[:space:]]*\[core\][[:space:]]*$/ && !inserted {
        print include_line
        print ""
        inserted = 1
      }
      { print }
      END { if (!inserted) exit 2 }
    ' "$CONF" > "$tmp_conf"

    backup
    install -m 0644 "$tmp_dropin" "$DROPIN"
    install -m 0644 "$tmp_conf" "$CONF"
    printf 'Enabled CachyOS %s repositories.\n' "$tier"
    echo "No packages were migrated and no database refresh was run."
    echo "Review $CONF and $DROPIN before running a full system update."
    ;;
  disable)
    [[ -e "$DROPIN" ]] || die "Goon CachyOS repository drop-in is not present."
    grep -qF "$INCLUDE_LINE" "$CONF" || die "pacman.conf does not reference the Goon-managed drop-in; refusing to guess."
    grep -q 'Managed by Goon OS' "$DROPIN" || die "Refusing to remove a drop-in not marked as Goon OS managed."
    tmp_conf="$(mktemp)"
    trap 'rm -f "$tmp_conf"' EXIT
    awk -v include_line="$INCLUDE_LINE" '$0 != include_line' "$CONF" > "$tmp_conf"
    backup
    install -m 0644 "$tmp_conf" "$CONF"
    rm -f "$DROPIN"
    echo "Disabled the Goon-managed CachyOS repository include."
    echo "Installed CachyOS packages are not automatically downgraded or replaced."
    ;;
  *) usage; exit 2 ;;
esac
