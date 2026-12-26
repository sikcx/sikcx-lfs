#!/usr/bin/env bash
set -Eeuo pipefail

echo "== LFS host readiness check =="
echo "This script only inspects the host. It does not install packages or change disks."
echo

if [[ $EUID -eq 0 ]]; then
  echo "ERROR: Run this check as your normal user, not root." >&2
  exit 1
fi

for cmd in bash gcc g++ ld make bison yacc shasum sha256sum awk sed grep tar xz gzip bzip2 find patch perl python3; do
  if command -v "$cmd" >/dev/null 2>&1; then
    printf 'OK   %-12s %s\n' "$cmd" "$(command -v "$cmd")"
  else
    printf 'MISS %-12s\n' "$cmd"
  fi
done

echo
echo "Compiler:"
if command -v gcc >/dev/null 2>&1; then gcc --version | head -n 1; else echo "gcc not found"; fi

echo
echo "Disk space:"
df -h "$HOME" | tail -n 1

echo
echo "Next: compare every required host package and version against the exact LFS book you selected."
echo "Official book: https://www.linuxfromscratch.org/lfs/"
