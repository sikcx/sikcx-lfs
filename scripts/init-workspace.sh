#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $EUID -eq 0 ]]; then
  echo "Do not run as root. Run as your normal build user." >&2
  exit 1
fi

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lfs.conf"

mkdir -p "$LFS_BUILD_DIR/sources" "$LFS_BUILD_DIR/tools" "$LFS_BUILD_DIR/build-logs"
chmod a+wt "$LFS_BUILD_DIR/sources"

cat <<EOF
Workspace created:
  Build:   $LFS_BUILD_DIR
  Sources: $LFS_BUILD_DIR/sources
  Tools:   $LFS_BUILD_DIR/tools
  Logs:    $LFS_BUILD_DIR/build-logs

No partitioning, formatting, mounting, package installation, or system changes were performed.
Read the current LFS book's host requirements and partitioning instructions before continuing.
EOF
