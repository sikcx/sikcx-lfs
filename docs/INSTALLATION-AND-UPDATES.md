# Comatozze OS — standalone installation and update architecture

Status: architecture specification for the next implementation phase. The current image is a live Archiso prototype; it is not yet a complete installer or a distributable, signed OS release.

## Product contract

Comatozze OS is a standalone, installable operating system. The supported installation target is a clean, user-selected drive. The installer must create the target system from the Comatozze live environment; users must not need to install Arch/CachyOS first, clone this source repository into the installed system, or run a post-install desktop conversion script.

The installer must never silently select a disk, repartition a disk, or format a filesystem. It must show the exact target device, model, capacity, existing partitions, selected filesystem, and all destructive operations before requiring a deliberate confirmation. Development and automated tests use disposable VM disks only.

## System layers

1. **Live environment:** boots from the Comatozze ISO, starts networking and the desktop, and provides the installer.
2. **Installer:** validates firmware, storage, memory, network, and target layout; creates filesystems; installs the base system and Comatozze package groups; configures users, initramfs, bootloader, and first boot.
3. **Installed base:** owns /etc/os-release, package repository configuration, kernel choices, initramfs hooks, boot entries, system services, and Comatozze defaults.
4. **Package layer:** pacman/libalpm is the only owner of host packages. Comatozze packages are distributed through signed pacman repositories. AUR packages remain community-maintained and clearly distinguished.
5. **Release layer:** GitHub hosts source, release notes, build metadata, and release-channel metadata. The GitHub source checkout is not copied over the live operating system.
6. **Recovery layer:** installation records the selected filesystem and boot configuration; supported snapshot/rollback integration is added only after it is tested end-to-end.

## Installer requirements

The graphical installer is a separate application, not an Archinstall handoff. It must provide:

- UEFI support as the initial required firmware target; legacy BIOS support is a separate, explicit test target.
- Clean-drive installation as the default documented workflow.
- Explicit disk selection and a destructive-operation summary.
- GPT partition layout with an EFI System Partition and a Linux root filesystem; optional separate home and swap choices must be documented.
- Btrfs subvolume layout only when the snapshot and rollback design is implemented and tested; otherwise use a simple supported filesystem layout.
- Optional full-disk encryption with recovery-key guidance and a tested boot flow.
- Network and mirror preflight, package signature verification, and installation logs.
- Bootloader installation, initramfs generation, fallback kernel entry, and boot-entry verification.
- User creation, locale, timezone, keyboard, hostname, and first-boot setup.
- A final summary and a clear failure path that does not pretend a partial installation succeeded.

No installer implementation may run destructive disk operations during CI. Installer tests must use loopback-backed or virtual disks created specifically for tests, never host disks.

## Update model

There are two separate update paths:

### System updates

The installed OS is updated through pacman and signed Comatozze package repositories. The command is:

    comatozze update --check
    comatozze update --apply

- Check reports updates using the configured repository metadata.
- Apply performs a complete supported system upgrade with pacman, including dependency and package hooks.
- The system package database remains exclusively managed by pacman.
- Kernel and initramfs package hooks perform their documented update work; boot entries retain a tested fallback.
- A package transaction is not reported as successful unless pacman exits successfully.
- Rollback is not advertised until the filesystem snapshot and boot recovery path is tested.

### Project and release information

GitHub is the source for release notes, source commits, build records, and release-channel metadata. It is not a privileged file-copy mechanism. The OS updater must never clone a development branch and overwrite /usr, /etc, boot files, or package-owned paths.

Release metadata must include at least: release version, channel, architecture, source commit, build identifier, artifact names, SHA-256 digests, and signing-key identity. Release metadata and package repositories must be authenticated. A checksum alone detects corruption but does not establish publisher authenticity. Production releases require detached signatures verified against a Comatozze public key shipped in the installed OS.

A release is eligible for stable only after package signatures, ISO checksum/signature, clean-drive installation, first boot, full upgrade, fallback boot, and recovery tests pass.

## Package and release infrastructure

- Pacman/ALPM is the only host package manager.
- Comatozze core packages are built as native Arch packages and published to a signed repository.
- Repository databases and packages are signed; package signing keys are managed offline and never committed to Git.
- GitHub Actions may validate source and build artifacts, but signing secrets are not stored in repository files or ordinary CI logs.
- Separate testing and stable channels prevent untested commits from becoming normal system updates.
- A release manifest is generated from the exact ISO and package set that was built; it is not hand-edited to claim tests that did not run.

## Current implementation boundary

The current branch contains an Archiso live-profile prototype, a GTK4 Hardware Center for read-only CPU/memory/graphics/storage/network/power inspection, and system utilities. The GTK4 Comatozze installer provides a branded graphical drive-selection and layout-review flow, read-only CPU/RAM/firmware/network preflight, and an integrated button to open the GTK Backup & Migration Center. The backup GUI is intended to be run from the existing Arch/CachyOS desktop before rebooting into the live USB; it disables backup creation in the live session so it cannot accidentally back up the temporary live user's home instead of the installed system. It writes a selective migration backup to a chosen destination and uses the existing migration CLI for archive creation; verification is available in Recovery Center. The planner excludes mounted, removable, read-only, undersized, and non-whole-disk targets. The GUI does not invoke Archinstall and contains no disk-writing backend; no partitioning, formatting, mounting, bootloader installation, or OS installation occurs. The live image stages a Comatozze-owned `/usr/lib/os-release`, `/etc/os-release` link, hostname, login banner, and message of the day. New desktop accounts receive Breeze Dark KDE and GTK defaults; zram uses a bounded compressed swap device (up to half of RAM, capped at 4 GiB), and Bluetooth plus power-profile services are enabled. A complete install engine, signed package repository, and tested rollback remain unfinished. The existing comatozze update command delegates to pacman; it is the correct foundation for system package updates. The old GitHub source-copy updater is not an OS updater and must not be presented as one.

### Implemented release-metadata foundation

The ISO build now emits a JSON `comatozze.release.v1` manifest. It records product identity, version, channel, architecture, source commit, UTC build time, ISO filename/size/SHA-256, and the package profile digest and package list. The version defaults to `0.1.0-dev`; channel defaults to `nightly`. Release builds should set `COMATOZZE_VERSION` and `COMATOZZE_CHANNEL` explicitly.

A build can sign the manifest with minisign by setting `COMATOZZE_MINISIGN_SECRET_KEY` to a protected secret-key file. The matching public key must be distributed through a trusted installation path, not downloaded from the same untrusted release location. `scripts/verify-release-manifest.sh` validates the manifest structure, signature (unless the explicit development-only `--allow-unsigned` option is used), and the local ISO's size and digest.

This is release-artifact integrity plumbing, not yet an over-the-air updater. The manifest verifier does not install packages, change boot files, or update the installed OS. Production release publication, public-key provisioning, signed package repositories, staged transactions, and tested rollback remain unfinished.

## Required release gates

1. Build the ISO in a pinned Arch/archiso environment.
2. Boot UEFI live media in a disposable VM.
3. Install to a disposable clean virtual disk.
4. Boot the installed system without the source repository present.
5. Verify desktop, networking, audio, storage, users, and services.
6. Verify signed repository metadata and a complete system upgrade.
7. Verify kernel update, fallback boot, and recovery from a failed boot.
8. Verify release artifact checksums and signatures.
9. Publish only the channel whose full test matrix passed.
