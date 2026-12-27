# Comatozze OS toolchain bootstrap

This repository now contains an executable first-stage cross-toolchain builder for the **x86_64 LFS 13.1-systemd** book.

## What it builds

- Binutils 2.47, pass 1
- GCC 16.2.0, pass 1 (C and C++ cross compiler)

The script follows the matching LFS Chapter 5 configuration and checks source archives against the book's published checksum manifest before extracting them. See the [Binutils pass 1 instructions](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/binutils-pass1.html) and [GCC pass 1 instructions](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/gcc-pass1.html).

## Run on CachyOS

From a normal, non-root shell in your cloned repository:

```bash
bash scripts/check-host.sh
bash scripts/init-workspace.sh
JOBS=2 bash scripts/build-toolchain-pass1.sh
bash scripts/verify-toolchain.sh
JOBS=2 bash scripts/build-toolchain-libc.sh
```

The pass 1 script creates its isolated sysroot at `$HOME/lfs/rootfs`, build directories at `$HOME/lfs/toolchain-build`, and logs at `$HOME/lfs/build-logs`. It does not install packages on CachyOS, change the host compiler, write to `/usr`, partition disks, or touch the bootloader.

The first run downloads and verifies the exact source versions required by this book edition. Keep at least 10 GB free for this stage and later work; the GCC pass 1 page estimates 5.8 GB for its build. Use a low parallelism value on machines with limited RAM (the default is two jobs).

## Important version detail

GCC's convenience prerequisite downloader may fetch a different MPC version. This build is pinned to the LFS 13.1-systemd recipe: GMP 6.3.0, MPFR 4.2.2, and MPC 1.4.1. The script obtains and verifies those exact archives itself.

## Next stages

The second script builds the Linux API headers, Glibc, and target Libstdc++ using the same Chapter 5 recipe. Completing Chapter 5 still does not produce a bootable operating system. Chapter 6 builds temporary tools, and later chapters install the final base system and kernel. Continue with the same LFS book edition throughout. Disk partitioning and bootloader testing remain VM-only.
