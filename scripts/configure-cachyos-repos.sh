#!/usr/bin/env bash
set -Eeuo pipefail

CONF="/etc/pacman.conf"
DROPIN="/etc/pacman.d/goon-cachyos-repos.conf"
KEY="F3B607488DB35A47"
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'EOF'
Usage:
  configure-cachyos-repos.sh enable
  configure-cachyos-repos.sh disable

Enable adds only the CPU-matched CachyOS v3/v4 repositories. It does not
install keys, download packages, replace pacman, or migrate installed packages.
Prerequisites: cachyos-keyring and the relevant mirrorlist package must already
be installed and reviewed from official CachyOS documentation.
EOF
}
[[ $EUID -eq 0 ]] || die "Run through sudo after reviewing the official CachyOS repository instructions."
cmd="${1:-help}"
[[ $# -gt 0 ]] && shift || true
[[ $# -eq 0 ]] || die "Unexpected extra arguments."
[[ -r "$CONF" ]] || die "Cannot read $CONF"
backup() {
  local dest="$CONF.goon-backup.$(date +%Y%m%d%H%M%S).$"
  cp -a -- "$CONF" "$dest"
  printf 'Backup: %s\n' "$dest"
}
case "$cmd" in
  enable)
    [[ ! -e "$DROPIN" ]] || die "Goon CachyOS repository drop-in already exists; inspect it before changing anything."
    command -v pacman-key >/dev/null 2>&1 || die "pacman-key is unavailable."
    command -v pacman >/dev/null 2>&1 || die "pacman is unavailable."
    tier="$(/usr/local/bin/goon-detect-cpu-tier 2>/dev/null || true)"
    case "$tier" in
      x86-64-v3) mirror="/etc/pacman.d/cachyos-v3-mirrorlist"; repos=$'[cachyos-v3]\nInclude = '"$mirror"$'\n\n[cachyos-core-v3]\nInclude = '"$mirror"$'\n\n[cachyos-extra-v3]\nInclude = '"$mirror" ;;
      x86-64-v4) mirror="/etc/pacman.d/cachyos-v4-mirrorlist"; repos=$'[cachyos-v4]\nInclude = '"$mirror"$'\n\n[cachyos-core-v4]\nInclude = '"$mirror"$'\n\n[cachyos-extra-v4]\nInclude = '"$mirror" ;;
      *) die "CPU tier is '$tier'. Keep generic Arch repositories; no optimized CachyOS repo will be enabled." ;;
    esac
    pacman -Q cachyos-keyring >/dev/null 2>&1 || die "cachyos-keyring is not installed. Follow official CachyOS keyring instructions first."
    [[ -r "$mirror" ]] || die "Required mirrorlist is missing: $mirror"
    key_listing="$(pacman-key --list-keys "$KEY" 2>/dev/null || true)"
    [[ -n "$key_listing" ]] || die "CachyOS signing key $KEY is missing from pacman-key."
    echo "CachyOS signing key details (compare this fingerprint with official documentation):"
    pacman-key --finger "$KEY"
    grep -qE '^[[:space:]]*\[core\][[:space:]]*
    tmp="$(mktemp)"
    trap 'rm -f "$tmp"' EXIT
    {
      printf '# Managed by Goon OS. Review /usr/local/lib/goon-os/configure-cachyos-repos.sh\n'
      printf '%s\n' "$repos"
    } > "$tmp"
    backup
    install -m 0644 "$tmp" "$DROPIN"
    awk '
      /^[[:space:]]*\[core\][[:space:]]*$/ && !inserted {
        print "Include = /etc/pacman.d/goon-cachyos-repos.conf"
        print ""
        inserted = 1
      }
      { print }
      END { if (!inserted) exit 2 }
    ' "$CONF" > "$CONF.goon-tmp"
    install -m 0644 "$CONF.goon-tmp" "$CONF"
    rm -f "$CONF.goon-tmp"
    printf 'Enabled CachyOS %s repositories.\n' "$tier"
    echo "No packages were migrated and no database refresh was run."
    echo "Review $CONF and $DROPIN, then run a normal full update only when ready."
    ;;
  disable)
    [[ -e "$DROPIN" ]] || die "Goon CachyOS repository drop-in is not present."
    grep -qF 'Include = /etc/pacman.d/goon-cachyos-repos.conf' "$CONF" || die "pacman.conf does not reference the Goon-managed drop-in; refusing to guess."
    grep -q 'Managed by Goon OS' "$DROPIN" || die "Refusing to remove a drop-in not marked as Goon OS managed."
    backup
    tmp="$(mktemp)"
    trap 'rm -f "$tmp"' EXIT
    awk '!/^[[:space:]]*Include[[:space:]]*=[[:space:]]*\/etc\/pacman\.d\/goon-cachyos-repos\.conf[[:space:]]*$/' "$CONF" > "$tmp"
    install -m 0644 "$tmp" "$CONF"
    rm -f "$DROPIN"
    echo "Disabled the Goon-managed CachyOS repository include."
    echo "Installed CachyOS packages are not automatically downgraded or replaced."
    ;;
  *) usage; exit 2 ;;
esac
 "$CONF" || die "Could not find [core] in pacman.conf; refusing to guess insertion point."
    grep -qF 'Include = /etc/pacman.d/goon-cachyos-repos.conf' "$CONF" && die "The Goon-managed include already exists in pacman.conf."
    for section in cachyos-v3 cachyos-core-v3 cachyos-extra-v3 cachyos-v4 cachyos-core-v4 cachyos-extra-v4; do
      grep -qE "^[[:space:]]*\\[$section\\][[:space:]]*$" "$CONF" && die "Repository section [$section] already exists in pacman.conf."
    done
    tmp="$(mktemp)"
    trap 'rm -f "$tmp"' EXIT
    {
      printf '# Managed by Goon OS. Review /usr/local/lib/goon-os/configure-cachyos-repos.sh\n'
      printf '%s\n' "$repos"
    } > "$tmp"
    backup
    install -m 0644 "$tmp" "$DROPIN"
    awk '
      /^[[:space:]]*\[core\][[:space:]]*$/ && !inserted {
        print "Include = /etc/pacman.d/goon-cachyos-repos.conf"
        print ""
        inserted = 1
      }
      { print }
      END { if (!inserted) exit 2 }
    ' "$CONF" > "$CONF.goon-tmp"
    install -m 0644 "$CONF.goon-tmp" "$CONF"
    rm -f "$CONF.goon-tmp"
    printf 'Enabled CachyOS %s repositories.\n' "$tier"
    echo "No packages were migrated and no database refresh was run."
    echo "Review $CONF and $DROPIN, then run a normal full update only when ready."
    ;;
  disable)
    [[ -e "$DROPIN" ]] || die "Goon CachyOS repository drop-in is not present."
    grep -q 'Managed by Goon OS' "$DROPIN" || die "Refusing to remove a drop-in not marked as Goon OS managed."
    backup
    tmp="$(mktemp)"
    trap 'rm -f "$tmp"' EXIT
    awk '!/^[[:space:]]*Include[[:space:]]*=[[:space:]]*\/etc\/pacman\.d\/goon-cachyos-repos\.conf[[:space:]]*$/' "$CONF" > "$tmp"
    install -m 0644 "$tmp" "$CONF"
    rm -f "$DROPIN"
    echo "Disabled the Goon-managed CachyOS repository include."
    echo "Installed CachyOS packages are not automatically downgraded or replaced."
    ;;
  *) usage; exit 2 ;;
esac
