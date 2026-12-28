# Comatozze OS

**An experimental, standalone Arch-based Linux distribution with a KDE Plasma desktop.**

Comatozze OS is intended to boot from its own live ISO and install directly onto a clean, user-selected drive. It is not a theme or post-install conversion layer for CachyOS, and a user should not need to install another Linux distribution first.

> **Development status:** experimental Archiso-based OS. The live image includes a GTK installer connected to a guarded UEFI clean-drive installation engine. The complete install → reboot → login → upgrade → recovery path has not yet passed the disposable-VM release gate. There is no signed Comatozze package repository or production stable release. Do not install on a physical data drive.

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

The GTK installer is connected to a separate guarded installation engine. The current implementation supports UEFI clean-drive installs only, uses GPT + Btrfs subvolumes, installs the configured Arch package set, configures a first user and desktop services, and installs GRUB with a removable-media fallback. It deliberately refuses ambiguous, mounted, removable, read-only, or insufficiently identified disks. This is still experimental: the complete install and first-boot workflow has not passed the disposable-VM release gate. Do not use it on a physical disk containing data. The CLI planner remains available as `comatozze-install-plan disks` and `comatozze-install-plan plan --target /dev/DEVICE --firmware uefi`. See docs/INSTALLATION-AND-UPDATES.md.

## System updates

The intended installed-system update command is:

    comatozze update --check
    comatozze update --apply

System packages are updated through pacman from authenticated, signed repositories. `--check` runs a non-installing full-upgrade preview (and may refresh repository metadata); `--apply` performs the complete upgrade after typed confirmation. GitHub supplies release metadata and ISO artifacts, never privileged file-copy updates.

ISO builds now emit a structured JSON release manifest containing the version, channel, architecture, source commit, ISO digest, and exact package-profile digest/list. Set `COMATOZZE_VERSION` and `COMATOZZE_CHANNEL` when building. For a locally signed manifest, set `COMATOZZE_MINISIGN_SECRET_KEY` to a protected minisign secret-key file. Verify with `scripts/verify-release-manifest.sh MANIFEST.json --public-key KEY`. Unsigned manifests are development-only; `--allow-unsigned` is intended for local tests. The project still has no published Comatozze signed package repository or production release key.

## Included development utilities

- comatozze info, status, and doctor: system summary, hardware/storage/service overview, and read-only health report.
- comatozze support-bundle: create a private-by-default diagnostic report without journal contents, network addresses, MAC addresses, home paths, or hardware serials; review it before sharing.
- comatozze update --check|--apply: inspect updates or apply a full pacman upgrade after typed confirmation.
- comatozze kernels: inspect installed kernel packages and boot-loader status.
- comatozze backup schedule DESTINATION [daily|weekly]: configure versioned home backups.
- comatozze recovery inspect: read-only filesystem, snapshot, package-log, and boot-error inspection.
- GTK4 welcome hub, searchable control center, Recovery Center (backup catalog, integrity verification, content inspection and non-destructive staged restore), Hardware Center (CPU, memory, graphics, storage, network and power inventory), Maintenance Center (read-only storage, package database, failed-service and memory checks), First Boot Assistant (read-only hostname, time zone, locale, network and desktop checklist), Network Center (connection, device, IP and DNS diagnostics), Desktop Experience Center (read-only KDE/GTK theme and session inventory), System Monitor (live CPU, memory, swap, disk, process, GPU and temperature overview), Driver Center (PCI driver bindings, loaded modules and firmware inventory), Gaming Center (local game launcher and Steam library discovery), Theme Studio (read-only Plasma/GTK theme inventory), Security Center (firewall, AppArmor, Secure Boot, mount and update indicators), Storage Center (disk, filesystem, Btrfs and SMART discovery), Audio Center (PipeWire and ALSA diagnostics), Bluetooth Center (controller and service diagnostics), Display Center (monitor and graphics diagnostics), Boot Center (bootloader and kernel diagnostics), Log Center (recent warnings and errors), and graphical installer planner; read-only disk inventory and JSON installation-plan generator; package helper, rootless Debian compatibility wrapper, CPU capability detector, and selective migration utility.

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


### Software Center

The GTK4 Software Center searches configured official pacman repositories and displays package details. Install/remove actions require a separate confirmation and open the existing `comatozze-pkg` CLI in Konsole; pacman presents its own transaction summary and confirmation. The GUI does not elevate itself, execute shell strings, or build AUR recipes.

### Backup integrity verification

Run `comatozze-migrate catalog /path/to/backup-parent` to list versioned migration backups and see which pass integrity checks. The catalog is read-only and returns a non-zero status if any backup needs review. Run `comatozze-migrate verify /path/to/backup` before inspecting or staging an individual backup. Verification checks mandatory manifest/payload checksums, every listed checksum entry, archive readability, and path safety. It does not guarantee that a restore will succeed on different hardware or prove that every application setting is portable. The Control Center includes a Backup verification launcher.

## Build and test quickly

See [the live ISO testing quickstart](docs/TESTING-QUICKSTART.md). To build and run a disposable QEMU test in one command on an Arch/CachyOS build host: `bash scripts/test-comatozze-live.sh --build --seconds 120 --output /tmp/comatozze-first-boot`. This does not install to the host and does not prove the desktop or installer is working.
