# Comatozze OS — standalone installation and updates

Status: **installer engine implementation in progress; not release-ready**.

The GTK installer currently provides drive inspection and a reviewed layout. A new UEFI clean-drive backend is being added, but it is not yet wired into the GTK flow or validated by disposable-VM installation and first-boot tests. Do not use the backend on a physical disk yet.

## Installer backend

The backend in `lib/comatozze/installer_engine.py` implements a UEFI-only clean-drive path: GPT, 1 GiB EFI System Partition, Btrfs root with `@`, `@home`, `@log`, and `@cache` subvolumes, pacstrap package installation, fstab generation, locale/timezone/hostname/user setup, NetworkManager and desktop service enablement, and GRUB installation.

It requires root, a fresh lsblk inventory, an unchanged disk serial, an unmounted non-removable writable whole disk, a minimum 20 GiB capacity, UEFI firmware, and an exact typed destructive confirmation. It never selects a target automatically. It intentionally does not support legacy BIOS, encryption, dual boot, or preserving existing partitions.

**This is not yet a complete installer release.** The GUI integration, privileged execution path, failure cleanup/recovery, and automated disposable-VM install/boot tests are required before physical-disk use.

## Safety contract

- Never run destructive tests against host disks.
- Use disposable QEMU virtual disks only.
- A successful package installation is not sufficient: boot the installed VM, verify the graphical desktop, networking, audio, user login, and a second reboot.
- Never describe a partially completed install as successful.
