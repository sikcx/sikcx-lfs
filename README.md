# Goon OS

**An experimental Arch-based, CachyOS-inspired Linux distribution.**

Goon OS is being developed in two directions: the original LFS work remains on `main`, while the `cachyos-inspired` branch prototypes an Archiso-based desktop edition. This is an independent project and is not affiliated with CachyOS.

> The Archiso branch currently contains an initial live-image profile generator and package selection. It is not yet a finished installer or a boot-tested operating system.

## Project status

- [x] LFS project scaffold and workspace preparation
- [x] Host inspection helper
- [x] Goon OS identity and customization profile
- [x] Package-management architecture proposal
- [ ] Complete minimal LFS base system
- [ ] Boot and validate in a disposable virtual machine
- [ ] Implement native package management
- [ ] Build desktop, hardware support, and installer

## Package-management direction

The current design proposal is:

- **pacman / ALPM** as the native package manager.
- **yay-compatible community build helper**, subject to Goon OS-specific build tooling and compatibility work.
- **APT + dpkg** for Debian compatibility inside an isolated root.
- Separate official, community, and Debian-compatibility repositories.
- A Goon OS ownership/conflict registry to coordinate and detect overlapping files.

Pacman and dpkg keep their own databases. They cannot safely share one native package database, and APT must not install directly into the native Goon OS root. See [the package-management design](docs/PACKAGE-MANAGEMENT.md).

## CachyOS-inspired Arch edition

See [the Arch edition plan](docs/CACHYOS-INSPIRED-EDITION.md). On an Arch/CachyOS build host with `archiso` installed, prepare a copied live-image profile with:

```bash
bash scripts/create-archiso-profile.sh
```

Review `out/profile`, then build the live ISO explicitly using the command printed by the script. Test only in a disposable VM. The initial image uses the standard Arch kernel; official CachyOS repository and kernel integration is a later milestone.

## Original LFS work

The `main` branch retains the LFS toolchain experiment and its documentation.

## Getting started

1. Read [the build plan](docs/BUILD-PLAN.md).
2. Read the official LFS book: https://www.linuxfromscratch.org/lfs/
3. Use a disposable VM and virtual disk for partitioning and bootloader work.
4. Run the host check as a normal user:

   ```bash
   bash scripts/check-host.sh
   ```

5. Initialize the workspace:

   ```bash
   bash scripts/init-workspace.sh
   ```

6. Follow one exact LFS book edition and variant from beginning to end.

## Customization

- [Goon OS profile](customize/PROFILE.md)
- [Package planning list](customize/packages.txt)
- [Visual customization](customize/THEMES.md)

## Safety

This repository's helper scripts are not a substitute for the official LFS book. They do not partition disks or install a bootloader. Never point destructive disk operations at your everyday installation or data drive. Use a disposable VM disk and verify its identity before proceeding.

Keep passwords, access tokens, private keys, and other secrets out of Git.


## Building the cross-toolchain

The repository now includes Chapter 5 build scripts for Binutils/GCC pass 1 and the Linux API headers, Glibc, and target Libstdc++ stages. Start with [the toolchain guide](docs/TOOLCHAIN.md). These scripts create an isolated sysroot under `$HOME/lfs/rootfs`; they do not install into CachyOS.
