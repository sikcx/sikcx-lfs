# Comatozze OS

**An experimental, standalone Arch-based Linux distribution with a KDE Plasma desktop.**

Comatozze OS is intended to boot from its own live ISO and install directly onto a clean, user-selected drive. It is not a theme or post-install conversion layer for CachyOS, and a user should not need to install another Linux distribution first.

> **Development status:** experimental live Archiso profile and desktop utilities. A complete Comatozze graphical installer, signed Comatozze package repository, successful clean-drive installation, and tested upgrade/recovery path are not yet complete. This repository does not currently provide a production-ready installer or stable OS release.

## Build the live image

Build from an Arch Linux or CachyOS development host with archiso installed. The host is only the build environment; it is not the installation target.

    bash scripts/build-comatozze-iso.sh

The build driver checks the host and package profile, prepares or audits out/profile, then invokes mkarchiso through sudo. It writes an ISO, SHA-256 checksum, and release manifest under out/iso. If you already have out/profile and want to apply newer repository profile changes, use bash scripts/build-comatozze-iso.sh --refresh-profile; the old profile is kept as a timestamped backup.

Review out/profile before building. A successful ISO build does not prove that the image boots or installs. Test only in a disposable VM with a disposable virtual disk.

## Intended installation experience

1. Boot the Comatozze live ISO from USB or a VM.
2. Open the Comatozze installer.
3. Select and verify a clean target drive.
4. Review the partitioning, filesystem, encryption, and bootloader plan.
5. Confirm the destructive operation explicitly.
6. Install the complete Comatozze OS, reboot, and complete first-boot setup.

**This workflow is the product target, not a completed feature.** The current launcher still hands off to upstream Archinstall and does not create a complete Comatozze installation. Do not use it to install on a real drive. The full requirements are in docs/INSTALLATION-AND-UPDATES.md.

## System updates

The intended installed-system update command is:

    comatozze update --check
    comatozze update --apply

System packages must be updated through pacman from authenticated, signed repositories. GitHub supplies source code, release notes, and release metadata; it must not be used to copy development-branch files over the installed operating system. Comatozze-owned signed package repositories and release channels are not implemented yet.

## Included development utilities

- comatozze info and comatozze doctor: system summary and read-only health report.
- comatozze update --check|--apply: inspect updates or apply a full pacman upgrade after typed confirmation.
- comatozze kernels: inspect installed kernel packages and boot-loader status.
- comatozze backup schedule DESTINATION [daily|weekly]: configure versioned home backups.
- comatozze recovery inspect: read-only filesystem, snapshot, package-log, and boot-error inspection.
- GTK4 control center, package helper, rootless Debian compatibility wrapper, CPU capability detector, and selective migration utility.

The host OS package database is owned only by pacman. APT/dpkg operate only inside the separate rootless Debian container. AUR recipes are untrusted community build instructions and must be reviewed.

## Development roadmap

- Standalone live image and clean-drive installer.
- Comatozze-owned signed native package repository.
- Release metadata, signatures, and testing/stable channels.
- Kernel fallback and tested boot recovery.
- Successful clean-drive install, first boot, system upgrade, and rollback tests.
- Hardware compatibility testing on Intel, AMD, and NVIDIA systems before claiming support.

See docs/INSTALLATION-AND-UPDATES.md, docs/CACHYOS-INSPIRED-EDITION.md, docs/PACKAGE-MANAGEMENT.md, and docs/RELEASE-AND-TEST-PLAN.md.

## Safety

Installer and filesystem development must use disposable VMs and virtual disks. Never test destructive disk operations on an everyday installation or data drive. Keep credentials and signing secrets out of Git.
