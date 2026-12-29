#!/usr/bin/env bash
# Install the explicitly requested Arch/CachyOS build and VM-test dependencies.
set -Eeuo pipefail

usage() {
  cat <<'EOF'
Usage: bash scripts/setup-arch-test-host.sh [--install]

Default: print the exact pacman command without changing the host.
--install: install the required packages with pacman after confirmation.

Packages: archiso, git, python, rsync, qemu-system-x86, qemu-img.
Run as a normal user with sudo configured. Never run this script as root.
EOF
}

INSTALL=0
while (($#)); do
  case "$1" in
    --install) INSTALL=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "ERROR: unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ $EUID -eq 0 ]]; then
  echo "ERROR: run as your normal user; sudo is invoked only for pacman." >&2
  exit 1
fi
if [[ ! -e /etc/arch-release && ! -e /etc/cachyos-release ]]; then
  echo "ERROR: this helper supports Arch Linux and CachyOS hosts only." >&2
  exit 1
fi
for cmd in pacman sudo; do
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "ERROR: required command missing: $cmd" >&2
    exit 1
  }
done

packages=(archiso git python rsync qemu-system-x86 qemu-img)
printf 'Required packages: %s\n' "${packages[*]}"
printf 'Command: sudo pacman -S --needed %s\n' "${packages[*]}"
if (( ! INSTALL )); then
  echo "Dry run only; no packages were installed."
  echo "Re-run with --install to install these prerequisites."
  exit 0
fi

read -r -p "Install these packages now? [y/N] " answer
case "$answer" in
  y|Y|yes|YES) sudo pacman -S --needed "${packages[@]}" ;;
  *) echo "Cancelled; no changes made."; exit 0 ;;
esac

echo
echo "Checking installed commands..."
missing=0
for cmd in mkarchiso git python3 rsync qemu-system-x86_64 qemu-img timeout sha256sum; do
  if command -v "$cmd" >/dev/null 2>&1; then
    printf 'OK   %s\n' "$cmd"
  else
    printf 'MISS %s\n' "$cmd"
    missing=1
  fi
done
if (( missing )); then
  echo "Some commands are still missing. Check pacman output and your PATH." >&2
  exit 1
fi
[[ -r /usr/share/archiso/configs/releng/profiledef.sh ]] || {
  echo "ERROR: Archiso releng profile not found." >&2
  exit 1
}
echo "Host prerequisites installed and verified."
