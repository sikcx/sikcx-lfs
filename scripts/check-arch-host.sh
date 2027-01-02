#!/usr/bin/env bash
set -Eeuo pipefail

if [[ ${EUID} -eq 0 ]]; then
  echo "Run this check as your normal user, not root." >&2
  exit 1
fi

fail=0
check_cmd() {
  if command -v "$1" >/dev/null 2>&1; then
    printf 'OK   %-18s %s\n' "$1" "$(command -v "$1")"
  else
    printf 'MISS %-18s %s\n' "$1" "$2"
    fail=1
  fi
}

echo "Comatozze OS Arch edition — build host preflight"
echo "This check does not install packages, modify the host, or build an ISO."
echo
check_cmd git "Install git with your host package manager"
check_cmd bash "Bash is required"
check_cmd mkarchiso "Install archiso on an Arch-based build host"
check_cmd pacman "Expected on an Arch/CachyOS build host"
check_cmd sudo "Install sudo; the build uses it only for mkarchiso"
check_cmd python3 "Install Python 3"
check_cmd rsync "Install rsync"
check_cmd sha256sum "Install coreutils"
if command -v shellcheck >/dev/null 2>&1; then
  printf 'OK   %-18s %s\n' "shellcheck" "$(command -v shellcheck)"
else
  echo "INFO shellcheck         optional; install it for extra script linting"
fi

if [[ -r /usr/share/archiso/configs/releng/profiledef.sh ]]; then
  echo "OK   archiso profile     /usr/share/archiso/configs/releng"
else
  echo "MISS archiso profile     /usr/share/archiso/configs/releng"
  fail=1
fi

avail_kb="$(df -Pk . | awk 'NR==2 {print $4}')"
avail_gb=$((avail_kb / 1024 / 1024))
printf 'INFO free space         %s GiB available in current filesystem\n' "$avail_gb"
if (( avail_gb < 20 )); then
  echo "WARN less than 20 GiB free; ISO builds may run out of space."
fi

echo
if (( fail )); then
  echo "Preflight found missing requirements. No changes were made."
  exit 1
fi
echo "Preflight passed. This does not certify that an ISO will build or boot."
