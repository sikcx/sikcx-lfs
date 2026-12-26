# Goon OS — CachyOS-class Arch edition

Goon OS is an independent Arch-based distribution aiming for a familiar, performance-focused desktop experience in the same class as CachyOS. It must not copy CachyOS branding, imply affiliation, or ship untested performance patches.

## Product target

The first release should feel like a polished performance-oriented Arch desktop:

- Arch rolling-release base and Archiso reproducible image build.
- KDE Plasma on Wayland as the default desktop, with a clean Goon OS theme and sensible defaults.
- CachyOS repository integration as an optional, explicitly tested layer. Pin signing keys and repository configuration; never blindly pipe remote scripts into a root shell.
- Kernel choices exposed in the installer and settings app: stable distro kernel, CachyOS kernel where compatible, and LTS fallback. Keep at least one known-good boot entry.
- CPU capability detection that selects only binaries supported by the machine. Keep a generic x86-64 fallback; never assume x86-64-v3/v4 or a particular vendor.
- Performance profiles that are measurable, reversible, and conservative by default. No opaque sysctl/tuning bundles.
- Btrfs + snapshot/rollback support as an installer option, with clear warnings and a recovery path.
- Hardware detection and driver guidance for Intel, AMD, and NVIDIA, without replacing working drivers automatically.
- A welcome/control-center app for updates, mirrors, kernels, snapshots, drivers, gaming tools, and troubleshooting.
- A graphical installer with filesystem, encryption, bootloader, desktop, and kernel choices; also retain a documented CLI install path.
- Native pacman/ALPM on the host, a reviewed Goon recipe helper with a yay-like workflow, and APT/dpkg only inside a managed Debian compatibility root.

## Package-manager boundaries

| Command | Scope |
|---|---|
| pacman | Native host packages and the only owner of the host package database |
| yay-like helper | Build and install reviewed community recipes through ALPM |
| apt / dpkg | Isolated Debian root only; never install into the host root |

The APT compatibility root must have its own filesystem/root path, package database, lifecycle commands, and clear file-sharing boundaries. Do not pretend that apt and pacman can safely co-own the same host files.

## Performance and reliability policy

1. Prefer upstream-supported features and measured changes over marketing flags.
2. Build generic packages for broad compatibility; publish optimized CPU tiers only after runtime capability checks and CI coverage.
3. Never ship a CPU-specific binary as the only build.
4. Keep a fallback kernel and boot entry.
5. Make tuning profiles opt-in, documented, reversible, and benchmarked against a baseline.
6. Use signed packages, reproducible build metadata where practical, staged repository promotion, and rollback on failed updates.
7. Run image, package, boot, installer, and upgrade tests in disposable virtual machines before recommending installation on real hardware.

## Implementation phases

### Phase 1 — Bootable live image
- [x] Archiso profile generator based on the installed releng profile.
- [x] Initial KDE-oriented package selection and Goon OS ISO identity.
- [ ] Build the ISO in CI or a controlled Arch build environment.
- [ ] Boot-test UEFI and BIOS modes in disposable VMs.
- [ ] Verify networking, audio, graphics, installer launch, and live-session shutdown.

### Phase 2 — CachyOS-class base
- [ ] Add an opt-in, signed CachyOS repository configuration with explicit trust and rollback documentation.
- [ ] Add CPU capability detection and safe repository-tier selection with generic fallback.
- [ ] Add kernel selection, LTS fallback, initramfs generation, and retained boot entries.
- [ ] Test upgrades and kernel rollback in VMs before enabling by default.

### Phase 3 — Installer and recovery
- [ ] Integrate a graphical installer with clear disk selection and destructive-action confirmation.
- [ ] Offer Btrfs snapshots and recovery integration as an explicit option.
- [ ] Support encryption and bootloader choices with preflight validation.
- [ ] Keep all destructive disk testing confined to disposable virtual disks.

### Phase 4 — Goon OS tools
- [ ] Welcome app and system control center.
- [ ] Package GUI for pacman, community recipes, Flatpak, and AppImage.
- [ ] Kernel manager, mirror ranking, snapshot manager, and diagnostics.
- [ ] Theme, wallpapers, branding, and first-boot setup.

### Phase 5 — Dual package ecosystem
- [ ] Implement a Goon community recipe format and yay-like workflow with review before build.
- [ ] Implement managed Debian compatibility root with apt/dpkg.
- [ ] Add explicit import/export and file-sharing commands; never merge package databases.
- [ ] Test package conflicts, cleanup, and recovery.

## Current implementation status

This branch is a prototype, not a finished distribution. The existing profile generator copies the installed Archiso releng profile into `out/profile` and adds a package list and ISO identity. It currently uses the standard Arch kernel. CachyOS repository integration, a custom kernel, installer, package helper, and Debian compatibility root are not implemented yet.

## Build requirements and commands

- Arch Linux or CachyOS build host with `archiso` and Git.
- Allow at least 20 GB free workspace for ISO work.
- Run preparation as a normal user:

```bash
bash scripts/create-archiso-profile.sh
```

Review `out/profile`. The separate ISO build command is:

```bash
sudo mkarchiso -v -w out/work -o out/iso out/profile
```

This writes build artifacts under the repository's `out/` directory. Boot-test only in a disposable VM first. Do not repartition or install onto the everyday host while developing the installer.
