#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lfs.conf"
BUILD_ROOT="${LFS_BUILD_DIR/#\~/$HOME}"
TOOLS="$BUILD_ROOT/rootfs/tools"
TARGET="$(uname -m)-lfs-linux-gnu"

if [[ $EUID -eq 0 ]]; then
  echo "Run as your normal user, not root." >&2
  exit 1
fi

for tool in "$TARGET-as" "$TARGET-ld" "$TARGET-gcc"; do
  if [[ -x "$TOOLS/bin/$tool" ]]; then
    printf 'OK  %s\n' "$TOOLS/bin/$tool"
    "$TOOLS/bin/$tool" --version | head -n 1
  else
    printf 'MISS %s\n' "$TOOLS/bin/$tool"
    exit 1
  fi
done

echo
echo "Compiler target:"
"$TOOLS/bin/$TARGET-gcc" -dumpmachine
echo
echo "Linker search paths:"
"$TOOLS/bin/$TARGET-ld" --verbose | grep 'SEARCH_DIR' | head -n 8
