# Comatozze OS — installation and updates

## Installer status

The live ISO now includes a GTK installation wizard connected to a standalone UEFI clean-drive installation engine. It creates a GPT layout with a 1 GiB EFI System Partition and a Btrfs system partition using separate root, home, log, and cache subvolumes. It installs the Arch package set with pacstrap, configures the first user, locale, timezone, hostname, network and desktop services, installs GRUB with a removable-media fallback path, and applies Comatozze branding and desktop tools.

The wizard requires a selected whole disk, a reviewed inventory, a unique hardware serial or WWN, an exact destructive phrase, matching account passwords, and a fresh safety scan. The engine refuses mounted, removable, read-only, undersized, swap-containing, disks without a unique hardware serial or WWN, or ambiguous disks. It only supports UEFI clean-drive installs; it does not preserve existing partitions, dual boot, or provide disk encryption.

**Release gate:** this implementation has not yet passed a full disposable-QEMU installation and first-boot test. Do not use it on the Latitude 3310 or any disk containing data until the VM install, reboot, login, network, desktop, and failure-recovery checks pass. A source build or a passing static test is not proof that the installed OS boots.

## Build

Build the ISO locally from source using the repository's documented build script. Test it first in a disposable UEFI QEMU VM with a newly created virtual disk. Never attach a host physical disk to installer tests.

## Backup and migration

Use Comatozze Backup & Migration from the existing Arch/CachyOS desktop and save to a separate drive before installing. A migration backup is a selective user-data/settings backup, not a complete disk image or a replacement for a verified independent backup.
