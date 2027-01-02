#!/usr/bin/env bash
set -Eeuo pipefail

DESTDIR="${1:-${DESTDIR:-}}"
[[ -n "$DESTDIR" ]] || { echo "Usage: $0 DESTDIR" >&2; exit 2; }
DESTDIR="$(realpath -m -- "$DESTDIR")"

install -d "$DESTDIR/usr/lib" "$DESTDIR/etc"
cat > "$DESTDIR/usr/lib/os-release" <<'OS'
NAME="Comatozze OS"
PRETTY_NAME="Comatozze OS"
ID=comatozze
ID_LIKE=arch
ANSI_COLOR="0;32"
HOME_URL="https://github.com/sikcx/sikcx-lfs"
DOCUMENTATION_URL="https://github.com/sikcx/sikcx-lfs"
SUPPORT_URL="https://github.com/sikcx/sikcx-lfs/issues"
BUG_REPORT_URL="https://github.com/sikcx/sikcx-lfs/issues"
LOGO=comatozze
OS
ln -sfn ../usr/lib/os-release "$DESTDIR/etc/os-release"
printf '%s\n' 'comatozze-live' > "$DESTDIR/etc/hostname"
cat > "$DESTDIR/etc/issue" <<'ISSUE'
\e[1;32mComatozze OS\e[0m — live environment
Kernel \r on \m
ISSUE
cat > "$DESTDIR/etc/motd" <<'MOTD'
Comatozze OS
A standalone Linux distribution in active development.

Useful commands:
  comatozze status
  comatozze doctor
  comatozze --help

This is a live development environment. Use a virtual machine for testing.
MOTD
printf 'Installed Comatozze OS identity into %s\n' "$DESTDIR"
