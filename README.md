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

- `goon-center`: GTK4 desktop control center for system information, diagnostics, power profiles, and launching package/Debian/installer tools.
- `goon-pkg`: native pacman front end and reviewed AUR source builds. AUR recipes remain untrusted community input.
- `goon-deb`: isolated Debian stable container managed with rootless Podman; APT/dpkg never share the host package database.
- `goonctl`: system information, diagnostics, updates, and reversible power-profile selection. Run `goonctl doctor` for a read-only health report.
- `goon-doctor`: checks pacman database consistency, systemd health, failed units, root filesystem space, memory availability, and DNS resolution. It never installs, removes, or changes system settings.
- `goon-detect-cpu-tier`: reports generic, x86-64-v3, or x86-64-v4 CPU capability.
- `goon-cachyos enable|disable`: opt-in configuration of matching CachyOS optimized repositories after the official keyring and mirrorlists have been installed and reviewed.
- `goon-install`: explicit-confirmation launcher for the upstream Archinstall TUI. It is not yet a Goon-specific graphical installer.
- `goon-migrate`: backs up user files, selected KDE/GTK preferences, user scripts, fonts, icons, themes, wallpapers, desktop launchers, native/AUR package inventories, cached foreign-package archives and available yay/paru build recipes, Flatpak IDs, enabled services and hardware summaries; verifies checksums; stages restores; and previews native package reinstalls.
- `scripts/install-goon-desktop.sh`: post-install package setup after an Archinstall-created Arch system.
- `scripts/configure-comatozze-plymouth-profile.sh`: adds the Plymouth initramfs hook and `splash` parameter to the generated BIOS/UEFI ISO boot templates.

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
