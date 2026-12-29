#!/usr/bin/env bash
set -Eeuo pipefail

# Comatozze OS / LFS 13.1-systemd Chapter 5: Linux headers, Glibc, target Libstdc++.
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lfs.conf"
[[ $EUID -ne 0 ]] || { echo "Run as a normal user, never root." >&2; exit 1; }

BUILD_ROOT="${LFS_BUILD_DIR/#\~/$HOME}"
SOURCES="$BUILD_ROOT/sources"
ROOTFS="$BUILD_ROOT/rootfs"
TOOLS="$ROOTFS/tools"
WORK="$BUILD_ROOT/toolchain-build"
LOGS="$BUILD_ROOT/build-logs"
TARGET="$(uname -m)-lfs-linux-gnu"
JOBS="${JOBS:-2}"
BOOK="https://www.linuxfromscratch.org/lfs/downloads/13.1-systemd"
PATCHES="https://www.linuxfromscratch.org/patches/lfs/13.1"
KERNEL="https://www.kernel.org/pub/linux/kernel/v7.x"
GNU="https://ftp.gnu.org/gnu"

die() { echo "ERROR: $*" >&2; exit 1; }
[[ "$LFS_VARIANT" == systemd ]] || die "Pinned to LFS 13.1-systemd."
[[ "$(uname -m)" == x86_64 ]] || die "This build targets x86_64."
[[ -x "$TOOLS/bin/$TARGET-gcc" && -x "$TOOLS/bin/$TARGET-ld" ]] || die "Run scripts/build-toolchain-pass1.sh first."
for cmd in make gcc patch wget md5sum readelf sed grep find; do command -v "$cmd" >/dev/null || die "Missing command: $cmd"; done

mkdir -p "$SOURCES" "$ROOTFS/usr" "$ROOTFS/lib" "$ROOTFS/lib64" "$WORK" "$LOGS"
export LFS="$ROOTFS" LFS_TGT="$TARGET"
export PATH="$TOOLS/bin:/usr/bin:/bin"
export LC_ALL=POSIX
umask 022

CHECKSUMS="$SOURCES/lfs-13.1-systemd-md5sums"
[[ -s "$CHECKSUMS" ]] || wget -O "$CHECKSUMS" "$BOOK/md5sums"

fetch_verified() {
  local file="$1" url="$2" line
  [[ -s "$SOURCES/$file" ]] || wget -c -O "$SOURCES/$file" "$url"
  line="$(grep -E "[[:space:]]${file//./\\.}$" "$CHECKSUMS" | head -n 1 || true)"
  [[ -n "$line" ]] || die "No official checksum entry for $file."
  (cd "$SOURCES" && printf '%s\n' "$line" | md5sum -c -) || die "Checksum failed: $file"
}

fetch_verified linux-7.1.8.tar.xz "$KERNEL/linux-7.1.8.tar.xz"
fetch_verified glibc-2.44.tar.xz "$GNU/glibc/glibc-2.44.tar.xz"
fetch_verified glibc-fhs-1.patch "$PATCHES/glibc-fhs-1.patch"
fetch_verified glibc-2.44-upstream_fixes-1.patch "$PATCHES/glibc-2.44-upstream_fixes-1.patch"

[[ -d "$SOURCES/linux-7.1.8" ]] || tar -xf "$SOURCES/linux-7.1.8.tar.xz" -C "$SOURCES"
[[ -d "$SOURCES/glibc-2.44" ]] || tar -xf "$SOURCES/glibc-2.44.tar.xz" -C "$SOURCES"
LINUX_SRC="$SOURCES/linux-7.1.8"
GLIBC_SRC="$SOURCES/glibc-2.44"
GCC_SRC="$SOURCES/gcc-16.2.0"
[[ -d "$GCC_SRC/libstdc++-v3" ]] || die "GCC source tree missing; run pass 1 first."

run_logged() {
  local name="$1"; shift
  echo "===== $name ====="
  "$@" 2>&1 | tee "$LOGS/$name.log"
}

# Linux API headers
if [[ ! -f "$ROOTFS/usr/include/linux/version.h" ]]; then
  cd "$LINUX_SRC"
  run_logged linux-headers-mrproper make mrproper
  run_logged linux-headers-build make headers
  find usr/include -type f ! -name '*.h' -delete
  cp -rv usr/include "$ROOTFS/usr/"
else
  echo "Linux API headers already installed; skipping."
fi

# Apply the exact LFS 13.1 Glibc patches once.
if [[ ! -f "$GLIBC_SRC/.comatozze-lfs-13.1-patched" ]]; then
  cd "$GLIBC_SRC"
  patch -Np1 -i "$SOURCES/glibc-fhs-1.patch"
  patch -Np1 -i "$SOURCES/glibc-2.44-upstream_fixes-1.patch"
  touch "$GLIBC_SRC/.comatozze-lfs-13.1-patched"
fi

# Glibc cross-build
if [[ ! -e "$ROOTFS/usr/lib/libc.so.6" ]]; then
  ln -sfv ../lib/ld-linux-x86-64.so.2 "$ROOTFS/lib64"
  ln -sfv ../lib/ld-linux-x86-64.so.2 "$ROOTFS/lib64/ld-lsb-x86-64.so.3"
  mkdir -p "$WORK/glibc-build"
  cd "$WORK/glibc-build"
  echo "rootsbindir=/usr/sbin" > configparms
  run_logged glibc-configure "$GLIBC_SRC/configure" \
    --prefix=/usr --host="$TARGET" --build="$("$GLIBC_SRC/scripts/config.guess")" \
    --disable-nscd libc_cv_slibdir=/usr/lib --enable-kernel=5.10
  run_logged glibc-make make "-j$JOBS"
  run_logged glibc-install make "DESTDIR=$ROOTFS" install
  sed '/RTLDLIST=/s@/usr@@g' -i "$ROOTFS/usr/bin/ldd"
else
  echo "Glibc already installed; skipping."
fi

# Verify the cross compiler is linking against the new target libc.
cd "$WORK"
printf 'int main(void){return 0;}\n' | "$TOOLS/bin/$TARGET-gcc" -x c - -v -Wl,--verbose > "$WORK/glibc-sanity.log" 2>&1
"$TOOLS/bin/$TARGET-readelf" -l a.out | grep -F 'ld-linux-x86-64.so.2'
grep -E -q "$ROOTFS/lib.*/S?crt[1in].*succeeded" "$WORK/glibc-sanity.log"
grep -Fq "$ROOTFS/usr/lib/libc.so.6" "$WORK/glibc-sanity.log" || grep -Fq "$ROOTFS/lib/libc.so.6" "$WORK/glibc-sanity.log"
rm -f a.out

# Target Libstdc++
if [[ ! -e "$ROOTFS/usr/lib/libstdc++.so" ]]; then
  mkdir -p "$WORK/libstdcxx-build"
  cd "$WORK/libstdcxx-build"
  run_logged libstdcxx-configure "$GCC_SRC/libstdc++-v3/configure" \
    --host="$TARGET" --build="$("$GCC_SRC/config.guess")" CXX="$TARGET-gcc" \
    --prefix=/usr --disable-multilib --disable-nls --disable-libstdcxx-pch \
    --with-gxx-include-dir="/tools/$TARGET/include/c++/16.2.0"
  run_logged libstdcxx-make make "-j$JOBS"
  run_logged libstdcxx-install make "DESTDIR=$ROOTFS" install
  rm -f "$ROOTFS"/usr/lib/libstdc++.la "$ROOTFS"/usr/lib/libstdc++exp.la \
    "$ROOTFS"/usr/lib/libstdc++fs.la "$ROOTFS"/usr/lib/libsupc++.la
else
  echo "Target Libstdc++ already installed; skipping."
fi

echo
echo "LFS 13.1 Chapter 5 toolchain stages complete."
echo "Sysroot: $ROOTFS"
echo "Logs:    $LOGS"
echo "Next: Chapter 6 temporary tools. Review the official book before continuing."
