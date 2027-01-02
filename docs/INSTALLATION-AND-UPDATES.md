# Comatozze OS — installation and updates

## Installer status

The live ISO now includes a GTK installation wizard connected to a standalone UEFI clean-drive installation engine. It creates a GPT layout with a 1 GiB EFI System Partition and a Btrfs system partition using separate root, home, log, and cache subvolumes. It installs the Arch package set with pacstrap, configures the first user, locale, timezone, hostname, network and desktop services, installs GRUB with a removable-media fallback path, and applies Comatozze branding and desktop tools.

The wizard requires a selected whole disk, a reviewed inventory, a unique hardware serial or WWN, an exact destructive phrase, matching account passwords, and a fresh safety scan. The engine tracks ownership of `/mnt`, refuses to unmount a pre-existing mount, and now fails explicitly if an installer-owned recursive unmount fails or leaves mounts behind. The engine refuses mounted, removable, read-only, undersized, swap-containing, disks without a unique hardware serial or WWN, or ambiguous disks. It only supports UEFI clean-drive installs; it does not preserve existing partitions, dual boot, or provide disk encryption.

**Release gate:** this implementation has not yet passed a full disposable-QEMU installation and first-boot test. Do not use it on the Latitude 3310 or any disk containing data until the VM install, reboot, login, network, desktop, and failure-recovery checks pass. A source build or a passing static test is not proof that the installed OS boots.

## Hardware compatibility boundary

The current physical-install target is **x86_64 PCs booted in UEFI mode**. The installer is a clean-disk installer, not a dual-boot or partition-preserving installer.

| Area | Current support / restriction |
|---|---|
| Firmware | UEFI only; Secure Boot must be disabled for this unsigned development build |
| CPU | 64-bit x86 Intel and AMD systems |
| Storage | SATA and NVMe whole disks with a unique hardware serial or WWN; minimum 20 GiB |
| Disk state | Target must be unmounted, not active swap, not read-only, non-removable, and not backing another active block device |
| Filesystems | New GPT + Btrfs layout; existing target contents are erased |
| Graphics | Mesa-based Intel/AMD graphics stack included; discrete GPU behavior still requires hardware testing |
| Networking | NetworkManager and common wireless utilities included; device firmware and individual Wi-Fi chipsets still require testing |
| Boot | GRUB UEFI install with removable-media fallback path |
| Not supported | Legacy BIOS/CSM, Secure Boot, dual boot, preserving existing partitions, encrypted target disks, or RAID/device-mapper target layouts |

The ISO includes Intel and AMD CPU microcode, Linux and Linux LTS kernels, common Linux firmware, Mesa, and Intel/Radeon Vulkan userspace. That improves broad hardware coverage but is not proof that every GPU, Wi-Fi adapter, Bluetooth controller, suspend path, or laptop hotkey works. NVIDIA proprietary-driver installation and hybrid-graphics switching are not yet validated.

**Physical-PC release checks still required:** boot the live USB on representative Intel and AMD UEFI desktops and laptops; verify keyboard, touchpad, display, Wi-Fi, Bluetooth, audio, sleep/wake and power behavior; install to a separate blank test SSD; then cold-boot and reboot from that SSD. A successful QEMU run alone cannot certify all physical hardware.

## Build

Build the ISO locally from source using the repository's documented build script. Test it first in a disposable UEFI QEMU VM with a newly created virtual disk. Never attach a host physical disk to installer tests.

## Backup and migration

Use Comatozze Backup & Migration from the existing Arch/CachyOS desktop and save to a separate drive before installing. A migration backup is a selective user-data/settings backup, not a complete disk image or a replacement for a verified independent backup.


## Updating an installed Comatozze system

The installed system has two separate update channels:

- **Comatozze source updates:** `comatozze update --check` compares the installed source commit with the official `sikcx/sikcx-lfs` `cachyos-inspired` branch. `comatozze update --apply` downloads that branch over HTTPS, checks that the downloaded commit matches the checked commit, takes an exclusive update lock, stages a fixed allowlist of first-party command/library files, verifies a backup archive under `/var/backups/comatozze-updates/`, then replaces files using same-filesystem temporary files and atomic renames. If deployment fails, it attempts to restore the previous files from the backup. Repository scripts are not executed as root. It does not run repository scripts as root.
- **Arch package updates:** the check uses `checkupdates` from `pacman-contrib`; applying package updates runs the normal full `sudo pacman -Syu` transaction. This is separate from the Comatozze source update.

Open **Comatozze Update Center** from the application menu, or run `comatozze update --check`. To apply both channels, run `comatozze update --apply`; each channel has a separate confirmation. Updates are not installed silently.

New user accounts receive a systemd user timer that checks both channels about every six hours and sends a desktop notification when updates are available. Repeated notifications for an unchanged update report are suppressed. On an existing account, enable it once with:

```bash
systemctl --user enable --now comatozze-update-check.timer
```

The GitHub source channel follows the repository's `cachyos-inspired` branch, not a signed stable-release channel. HTTPS and commit consistency checks protect transport and race consistency, but they are not a cryptographic maintainer signature. This is a development update mechanism, not a production-grade signed release/update repository. Review changes and keep independent backups. The source updater has per-file atomic replacement and best-effort rollback from its backup archive, but this is not a complete filesystem transaction. It does not roll back package-manager transactions, kernel/initramfs changes, bootloader changes, or every possible new/deleted file. Keep independent backups.

The periodic checker only checks and notifies; it never installs updates. A source update or package upgrade can still require a reboot. Do not assume that a successful update check proves an update will boot correctly.
