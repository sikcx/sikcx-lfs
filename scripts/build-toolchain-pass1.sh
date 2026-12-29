#!/usr/bin/env bash
set -Eeuo pipefail

# Comatozze OS / LFS 13.1-systemd Chapter 5: Binutils pass 1 + GCC pass 1.
# All generated files stay under $HOME/lfs; this never writes to /usr or /boot.

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lfs.conf"

if [[ $EUID -eq 0 ]]; then
  echo "ERROR: run as your normal CachyOS user, never as root." >&2
  exit 1
fi

BUILD_ROOT="${LFS_BUILD_DIR/#\~/$HOME}"
SOURCES="$BUILD_ROOT/sources"
ROOTFS="$BUILD_ROOT/rootfs"
WORK="$BUILD_ROOT/toolchain-build"
LOGS="$BUILD_ROOT/build-logs"
TOOLS="$ROOTFS/tools"
TARGET="$(uname -m)-lfs-linux-gnu"
JOBS="${JOBS:-2}"
BOOK="https://www.linuxfromscratch.org/lfs/downloads/13.1-systemd"
GNU="https://ftp.gnu.org/gnu"

mkdir -p "$SOURCES" "$ROOTFS" "$WORK" "$LOGS" "$TOOLS"
chmod a+wt "$SOURCES"
export LFS="$ROOTFS" LFS_TGT="$TARGET"
export PATH="$TOOLS/bin:/usr/bin:/bin"
export LC_ALL=POSIX
umask 022

die() { echo "ERROR: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "Missing host command: $1"; }

for cmd in bash make gcc g++ ld awk sed grep tar xz wget md5sum; do need "$cmd"; done
[[ "$(uname -m)" == x86_64 ]] || die "This first Comatozze OS build targets x86_64 only."
[[ "$LFS_VARIANT" == systemd ]] || die "This script is pinned to LFS 13.1-systemd."
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || die "JOBS must be a positive integer."

# Fetch the book's checksum manifest, then verify every archive against it.
CHECKSUMS="$SOURCES/lfs-13.1-systemd-md5sums"
if [[ ! -s "$CHECKSUMS" ]]; then
  wget -O "$CHECKSUMS.tmp" "$BOOK/md5sums"
  mv "$CHECKSUMS.tmp" "$CHECKSUMS"
fi

fetch_verified() {
  local file="$1" url="$2"
  if [[ ! -s "$SOURCES/$file" ]]; then
    wget -c -O "$SOURCES/$file" "$url"
  fi
  local line
  line="$(grep -E "[[:space:]]${file//./\\.}$" "$CHECKSUMS" | head -n 1 || true)"
  [[ -n "$line" ]] || die "No official LFS checksum entry found for $file; refusing to build."
  (cd "$SOURCES" && printf '%s\n' "$line" | md5sum -c -) || die "Checksum failed: $file"
}

fetch_verified "binutils-2.47.tar.xz" "$GNU/binutils/binutils-2.47.tar.xz"
fetch_verified "gcc-16.2.0.tar.xz" "$GNU/gcc/gcc-16.2.0/gcc-16.2.0.tar.xz"
fetch_verified "mpfr-4.2.2.tar.xz" "$GNU/mpfr/mpfr-4.2.2.tar.xz"
fetch_verified "gmp-6.3.0.tar.xz" "$GNU/gmp/gmp-6.3.0.tar.xz"
fetch_verified "mpc-1.4.1.tar.xz" "$GNU/mpc/mpc-1.4.1.tar.xz"

extract_once() {
  local archive="$1" expected="$2"
  if [[ ! -d "$expected" ]]; then
    tar -xf "$SOURCES/$archive" -C "$SOURCES"
  fi
  [[ -d "$expected" ]] || die "Extraction did not create $expected"
}

extract_once "binutils-2.47.tar.xz" "$SOURCES/binutils-2.47"
extract_once "gcc-16.2.0.tar.xz" "$SOURCES/gcc-16.2.0"

# LFS 13.1 expects these exact prerequisite versions, regardless of what the
# host distro or GCC's convenience downloader happens to have installed.
GCC_SRC="$SOURCES/gcc-16.2.0"
for spec in "mpfr:mpfr-4.2.2.tar.xz" "gmp:gmp-6.3.0.tar.xz" "mpc:mpc-1.4.1.tar.xz"; do
  name="${spec%%:*}"
  archive="${spec#*:}"
  version="${archive#"$name"-}"
  version="${version%.tar.*}"
  marker="$GCC_SRC/$name/.comatozze-lfs-version-$version"
  if [[ ! -f "$marker" ]]; then
    if [[ -d "$GCC_SRC/$name" && ! -e "$GCC_SRC/$name.host-prerequisite-backup" ]]; then
      mv "$GCC_SRC/$name" "$GCC_SRC/$name.host-prerequisite-backup"
    fi
    if [[ ! -d "$GCC_SRC/$name" ]]; then
      tar -xf "$SOURCES/$archive" -C "$GCC_SRC"
      mv "$GCC_SRC/$name-$version" "$GCC_SRC/$name"
    fi
    [[ -d "$GCC_SRC/$name" ]] || die "Could not prepare GCC prerequisite: $name"
    touch "$marker"
  fi
done

run_logged() {
  local name="$1"; shift
  echo
  echo "===== $name ====="
  "$@" 2>&1 | tee "$LOGS/$name.log"
}

# Binutils pass 1
if [[ ! -x "$TOOLS/bin/$TARGET-ld" ]]; then
  mkdir -p "$WORK/binutils-build"
  cd "$WORK/binutils-build"
  run_logged binutils-pass1-configure "$SOURCES/binutils-2.47/configure" \
    --prefix="$TOOLS" --with-sysroot="$ROOTFS" --target="$TARGET" \
    --disable-nls --enable-gprofng=no --disable-werror --enable-new-dtags \
    --enable-default-hash-style=gnu
  run_logged binutils-pass1-make make "-j$JOBS"
  run_logged binutils-pass1-install make install
else
  echo "Binutils pass 1 already present; skipping."
fi

# GCC pass 1
if [[ ! -x "$TOOLS/bin/$TARGET-gcc" ]]; then
  if [[ "$(uname -m)" == x86_64 ]]; then
    sed -e '/m64=/s/lib64/lib/' -i "$GCC_SRC/gcc/config/i386/t-linux64"
  fi
  mkdir -p "$WORK/gcc-build"
  cd "$WORK/gcc-build"
  run_logged gcc-pass1-configure "$GCC_SRC/configure" \
    --target="$TARGET" --prefix="$TOOLS" --with-glibc-version=2.44 \
    --with-sysroot="$ROOTFS" --with-newlib --without-headers \
    --enable-default-pie --enable-default-ssp --disable-fixincludes \
    --disable-nls --disable-shared --disable-multilib --disable-threads \
    --disable-libatomic --disable-libgomp --disable-libquadmath \
    --disable-libssp --disable-libvtv --disable-libstdcxx \
    --enable-languages=c,c++
  run_logged gcc-pass1-make make "-j$JOBS"
  run_logged gcc-pass1-install make install
  cat "$GCC_SRC"/gcc/{limitx,glimits,limity}.h > "$("$TOOLS/bin/$TARGET-gcc" -print-file-name=include)/limits.h"
else
  echo "GCC pass 1 already present; skipping."
fi

echo
echo "PASS 1 COMPLETE"
echo "Target:  $TARGET"
echo "Tools:   $TOOLS"
echo "Sysroot: $ROOTFS"
echo "Logs:    $LOGS"
echo "Next: Linux API headers, Glibc, then Libstdc++ — follow the matching LFS 13.1-systemd Chapter 5 pages."
