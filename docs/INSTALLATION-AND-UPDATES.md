# Comatozze OS — installation and updates

## Installer status

The live ISO now includes a GTK installation wizard connected to a standalone UEFI clean-drive installation engine. It creates a GPT layout with a 1 GiB EFI System Partition and a Btrfs system partition using separate root, home, log, and cache subvolumes. It installs the Arch package set with pacstrap, configures the first user, locale, timezone, hostname, network and desktop services, installs GRUB with a removable-media fallback path, and applies Comatozze branding and desktop tools.

The wizard requires a selected whole disk, a reviewed inventory, a unique hardware serial or WWN, an exact destructive phrase, matching account passwords, and a fresh safety scan. The engine refuses mounted, removable, read-only, undersized, swap-containing, disks without a unique hardware serial or WWN, or ambiguous disks. It only supports UEFI clean-drive installs; it does not preserve existing partitions, dual boot, or provide disk encryption.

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
