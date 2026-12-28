# Comatozze OS — CachyOS-class Arch edition

Comatozze OS is an independent Arch-based distribution aiming for a familiar, performance-focused desktop experience in the same class as CachyOS. It must not copy CachyOS branding, imply affiliation, or ship untested performance patches.

## Product target

- Arch rolling-release base and Archiso reproducible image build.
- KDE Plasma desktop with Comatozze OS utilities and sensible defaults.
- Optional CachyOS optimized repositories selected only after CPU capability checks and explicit trust review.
- Generic Arch kernel plus Linux LTS fallback; CachyOS kernel variants remain future work.
- Reversible power profiles rather than opaque tuning bundles.
- A Comatozze control-center application for diagnostics, package tools, and power profiles.
- A safe installer path with explicit disk-selection warnings; graphical installation remains future work.
- Native pacman/ALPM on the host, an AUR-style helper that reviews recipes before unprivileged builds, and APT/dpkg only inside an isolated rootless Debian container.

## Package-manager boundaries

| Command | Scope |
|---|---|
| pacman | Native host packages and the only owner of the host package database |
| comatozze-pkg | Native pacman front end and reviewed AUR source builds |
| apt / dpkg | Isolated Debian Podman container only; never install into the host root |

The Debian container has its own filesystem and dpkg database. Do not share host system directories or package databases.

## Performance and reliability policy

1. Prefer upstream-supported features and measured changes over marketing flags.
2. Keep generic x86-64 packages as the mandatory fallback.
3. Select optimized repositories only after runtime CPU feature checks.
4. Keep a fallback kernel and boot entry; verify actual boot behavior before release.
5. Make power tuning opt-in, documented, reversible, and benchmarked against a baseline.
6. Use signed packages, reproducible build metadata where practical, staged repository promotion, and rollback on failed updates.
7. Run image, package, boot, installer, and upgrade tests in disposable virtual machines before recommending installation on real hardware.

## Implementation phases

### Phase 1 — Bootable live image
- [x] Archiso profile generator based on the installed releng profile.
- [x] KDE package selection, generic kernel and Linux LTS fallback packages.
- [x] Comatozze OS utilities and desktop launchers copied into the live overlay.
- [x] Plymouth initramfs hook and `splash` kernel parameter wired into generated BIOS/UEFI boot templates.
- [ ] Build the ISO in a controlled Arch build environment.
- [ ] Boot-test UEFI and BIOS modes in disposable VMs.
- [ ] Verify networking, audio, graphics, live-session shutdown, and boot menu.

### Phase 2 — CachyOS-class base
- [x] Runtime CPU feature detector for generic x86-64, v3, and v4.
- [x] Opt-in repository configurator with backup/disable path and keyring/mirrorlist preflight.
- [ ] Verify optimized package resolution and package signatures on matching VMs.
- [ ] Add CachyOS kernel packages only after bootloader, initramfs, and rollback tests.
- [ ] Test upgrades and kernel rollback before enabling anything by default.

### Phase 3 — Installer and recovery
- [x] Read-only GTK installer preview with drive inventory and dry-run layout planning; no installer backend is shipped.
- [x] Post-install desktop setup script for an existing Arch installation (separate from the live ISO).
- [ ] Build a Comatozze graphical installer only after disposable-VM disk-write and recovery tests pass.
- [ ] Add filesystem, encryption, bootloader, and recovery choices with preflight validation.
- [ ] Offer Btrfs snapshots and rollback only after testing the complete recovery path.

### Phase 4 — Comatozze OS tools
- [x] GTK4 control-center application for system information, diagnostics, power profiles, and terminal launchers.
- [x] Dark Breeze KDE/GTK defaults for new accounts and the development desktop setup, bounded zram, Bluetooth service, and power-profile service.
- [x] Everyday apps: Gwenview, Okular, VLC, KCalc, Filelight, Fastfetch, and btop.
- [x] KDE/GTK integration, KDE Connect, media/document thumbnail support.
- [x] Firewalld, CUPS printing, and automatic system time synchronization enabled in the live image.
- [x] Installer live preflight summary for CPU, RAM, firmware mode, and NetworkManager connection state.
- [x] Expanded read-only laptop diagnostics for CPU, GPU acceleration (Vulkan/VA-API), RAM, USB, NVMe/SMART discovery, Wi-Fi, audio, battery, power profiles, thermals and fans.
- [x] Live-session safety defaults: no passwordless root, no automatic volume mounting, and no Archinstall or partition-manager GUI in the live image.
- [x] comatozze-migrate selective CachyOS/Arch backup, checksum verification, staged user-data restore, and native package preview/reinstall, opt-in Flatpak restore, foreign package version metadata, cached package archives, and available yay/paru build-recipe files.
- [x] GTK Backup & Migration Center with external-destination selection and guarded backup creation; live USB sessions disable creation so backups are made from the existing CachyOS/Arch desktop.
- [x] Native pacman helper and AUR source-build review flow.
- [x] Flatpak application inventory and opt-in per-user restore from a configured Flathub remote.\n- [ ] Add AppImage management and kernel/mirror/snapshot controls.
- [ ] Add final theme, wallpapers, accessibility review, and first-boot setup.

### Phase 5 — Dual package ecosystem
- [x] AUR-compatible source-build workflow with PKGBUILD and install-script review before makepkg.
- [x] Rootless Podman Debian compatibility environment with apt/dpkg isolated from the host.
- [ ] Add Comatozze-owned signed package repositories and reproducible build infrastructure.
- [ ] Add ownership/conflict reporting and integration tests.
- [ ] Test package conflicts, interrupted transactions, export, cleanup, and recovery.

## Current implementation status

This branch is an experimental prototype. The live profile now contains Comatozze OS utilities, a GTK4 control center, a terminal package helper, a rootless Debian container wrapper, CPU-tier detection, a guarded CachyOS repository configurator, and a Plymouth splash theme wired into the generated initramfs and BIOS/UEFI boot templates. The splash integration is covered by an isolated profile test; the resulting ISO still needs a real build and VM boot test. The optional repository configurator does not import signing keys, replace pacman, or mass-migrate installed packages.

The migration utility backs up visible user folders, a conservative KDE/GTK preference allowlist, user scripts, installed fonts/icons/themes/wallpapers and desktop launchers, package inventories, Flatpak app IDs, enabled services, and hardware/storage summaries. It excludes credentials, browser profiles, hidden app state, /etc, bootloader data, package databases and raw disk images. Restore is staged and never overwrites existing home files; native packages and Flatpaks require explicit confirmation; foreign/AUR packages are captured with installed version metadata, matching cached package archives when present, and selected PKGBUILD/.SRCINFO/install/patch files from yay/paru caches. `comatozze-migrate foreign BACKUP_DIRECTORY` stages these artifacts for inspection; cached archives can be installed only after an explicit confirmation. Build recipes are never run automatically and must be treated as untrusted code. It has isolated automated tests but has not yet been exercised on a real CachyOS installation.

The installer is deliberately a read-only preview: it inventories drives and generates a dry-run layout proposal. The live image does not ship Archinstall or a partition-manager GUI, does not grant passwordless root access, and disables automatic volume mounting. A real Comatozze installer has not been implemented; no installation or disk-write capability is claimed.

No ISO build, package-resolution run, VM boot test, or stable release is claimed yet.

## Build requirements and commands

- Arch Linux or CachyOS build host with archiso and Git.
- Allow at least 20 GB free workspace for ISO work.
- Run preparation as a normal user:

~~~
bash scripts/check-arch-host.sh
bash scripts/validate-arch-profile.sh
bash scripts/create-archiso-profile.sh
bash scripts/audit-archiso-profile.sh
~~~

Review out/profile. The separate ISO build command is:

~~~
sudo mkarchiso -v -w out/work -o out/iso out/profile
~~~

Boot-test only in a disposable VM first. Do not repartition or install onto the everyday host while developing the installer.
