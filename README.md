# Comatozze OS

**An experimental Arch-based, CachyOS-inspired Linux distribution.**

Comatozze OS is an independent project. The original Linux From Scratch experiment remains on main; the cachyos-inspired branch develops an Archiso-based desktop edition.

> Status: the Arch edition has a KDE live profile, GTK4 control center, pacman/AUR helper, rootless Debian compatibility wrapper, CPU-tier detector, read-only system doctor, guarded CachyOS repository configurator, an experimental Archinstall handoff, and Plymouth boot-splash configuration in the ISO profile. It is not yet a built or boot-tested ISO or finished graphical installer.

## Build the live image

Build from an Arch Linux or CachyOS host with archiso installed. Review the package list and profile before building:

~~~
bash scripts/build-comatozze-iso.sh
~~~

The driver runs preflight checks, validates package names against the local pacman sync databases, prepares or audits `out/profile`, then invokes `mkarchiso` through sudo. It writes an ISO, SHA-256 checksum, and release manifest under `out/iso`. If you already have `out/profile` and want to apply newer repository profile changes, use `bash scripts/build-comatozze-iso.sh --refresh-profile`; the old profile is kept as a timestamped backup. If your sync databases are unavailable or you deliberately need to skip package resolution, use `--skip-package-check` and review the package list yourself.

For manual control, the individual steps remain available:

~~~
bash scripts/check-arch-host.sh
bash scripts/validate-arch-profile.sh
bash scripts/check-package-resolution.sh
bash scripts/create-archiso-profile.sh
bash scripts/audit-archiso-profile.sh
sudo mkarchiso -v -w out/work -o out/iso out/profile
~~~

Review `out/profile` before building. A successful ISO build does not prove that the image boots; test UEFI and BIOS modes in a disposable VM.

## Included Comatozze OS utilities

The canonical user-facing command is `comatozze`; the older `goon-*` command names remain installed only as compatibility aliases while scripts are migrated.

- `comatozze info` and `comatozze doctor`: system summary and read-only health report.
- `comatozze update --check|--apply`: inspect available updates or apply a full pacman upgrade after typed confirmation.
- `comatozze kernels`: inspect installed kernel packages and boot-loader status. It does not remove kernels or edit boot entries.
- `comatozze backup schedule DESTINATION [daily|weekly]`: configure a user-level systemd timer for versioned home backups. `comatozze backup run` runs one snapshot; `unschedule` disables future runs without deleting snapshots. SSH keys, GPG keys, keyrings, and caches are excluded.
- `comatozze recovery inspect`: read-only filesystem, Snapper, package-log, and boot-error inspection. It never performs rollback or repair.
- `goon-center`: GTK4 desktop control center (legacy executable name; displayed as Comatozze OS).
- `goon-pkg`, `goon-deb`, `goon-cachyos`, `goon-install`, and `goon-migrate`: existing package, Debian-container, repository, installer, and migration tools; legacy command names retained for compatibility.
- `goon-detect-cpu-tier`: reports generic, x86-64-v3, or x86-64-v4 CPU capability.
- `scripts/install-goon-desktop.sh`: post-install package setup (legacy script filename).
- `scripts/configure-comatozze-plymouth-profile.sh`: adds the Plymouth initramfs hook and `splash` parameter to generated BIOS/UEFI ISO boot templates.



## Installation prototype

The current prototype uses a two-stage process:
1. Boot the live ISO and use the experimental Archinstall launcher only in a disposable VM.
2. After installing and booting into the Arch system, clone this branch and run scripts/install-goon-desktop.sh after reviewing the package list. For example:

~~~
git clone --branch cachyos-inspired https://github.com/sikcx/sikcx-lfs.git comatozze-os
cd comatozze-os
bash scripts/install-goon-desktop.sh
~~~

This flow has not been VM-tested. It does not yet configure a custom Comatozze bootloader layout or provide a graphical disk installer.

## CachyOS migration and backup

On the existing CachyOS system, connect a separate backup drive and run:

~~~
goon-migrate backup /path/to/external-drive

For a separate versioned home-folder backup, you can also configure the Comatozze scheduler:

~~~
comatozze backup schedule /path/to/external-drive weekly
comatozze backup run
~~~
~~~

Copy the complete goon-migration-* folder to a second safe location. On the new Comatozze OS system:

~~~
goon-migrate inspect /path/to/goon-migration-DATE
goon-migrate restore /path/to/goon-migration-DATE
goon-migrate packages /path/to/goon-migration-DATE
~~~

Restore extracts to ~/.local/share/goon-migration first. After inspecting staged files, optional --merge copies files that do not already exist. Native package installation requires a separate --apply and typed confirmation. Foreign/AUR packages include saved version metadata, any matching pacman-cache package archives, and available PKGBUILD/.SRCINFO/install/patch files from yay or paru caches. Preview them with goon-migrate foreign /path/to/goon-migration-DATE; cached archives can be installed only with --apply-archives and typed confirmation. Build recipes are never executed automatically and must be inspected as untrusted code.

The backup intentionally excludes browser profiles, credentials, SSH keys, hidden app profiles, /etc, bootloader configuration, kernel modules, package databases and raw disk images. It is a selective migration backup, not a complete system image. Recreate hardware-specific settings on the new install rather than copying CachyOS boot and driver configuration.

## Package manager boundaries

- Pacman/ALPM is the only package manager for the host OS.
- AUR recipes are untrusted community build instructions; inspect the PKGBUILD and install scripts. Builds run as the normal user.
- Debian APT/dpkg run only inside the separate rootless Podman container.
- Never share host system directories or package databases between pacman and dpkg.

## Architecture and roadmap

- CachyOS-class Arch edition plan: docs/CACHYOS-INSPIRED-EDITION.md
- CachyOS repository and CPU integration: docs/CACHYOS-INTEGRATION.md
- Performance and CPU compatibility policy: docs/PERFORMANCE-AND-COMPATIBILITY.md
- Release and VM test plan: docs/RELEASE-AND-TEST-PLAN.md
- Package manager implementation: docs/PACKAGE-MANAGEMENT.md
- Package manager isolation boundaries: docs/PACKAGE-MANAGER-BOUNDARIES.md

## Still outstanding

- A Comatozze-specific graphical installer with tested disk layouts, encryption, bootloader, and recovery.
- Successful package resolution, ISO build, VM boot tests, and release artifacts.
- CachyOS kernel integration and tested bootloader fallback entries.
- Actual CPU-optimized package builds; detection and guarded repo selection are implemented, not custom compilation.
- Comatozze-owned signed package repositories and reproducible build infrastructure.
- Tested upgrade, rollback, and recovery workflows.

## Original LFS work

The main branch retains the original LFS toolchain experiment. The Arch edition is developed separately on cachyos-inspired.

## Development safety

Use disposable VMs and virtual disks for installer, filesystem, and bootloader work. Never test destructive disk operations on your everyday installation or data drive. Keep credentials and signing secrets out of Git.
