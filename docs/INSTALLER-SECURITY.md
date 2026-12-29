# Comatozze OS installer safety contract

## Current implementation boundary

The graphical installer has a read-only planning stage and a separate privileged installation engine:

- `lib/comatozze/installer_plan.py` inspects the current `lsblk` inventory, proposes a UEFI/GPT layout, fingerprints the inventory, and validates the typed review phrase. It never writes to disks.
- `lib/comatozze/installer_engine.py` is the destructive backend invoked by the live GTK installer after the user confirms the exact target identity. It requires root, UEFI, Secure Boot disabled, a unique hardware serial or WWN, an unmounted whole disk, and an exact `ERASE /dev/... serial|wwn:...` confirmation.
- The GTK UI stages a short-lived per-user configuration file and invokes only the fixed installer-engine command through its narrowly scoped sudoers entry. The engine removes the configuration file on exit.

The presence of this backend does **not** mean the installer has passed its release gate. A full disposable-VM install, installed-system boot, login, second reboot, failure recovery, and physical-hardware validation remain mandatory before recommending installation on a real computer.

## Required invariants

1. **Whole disks only.** A target must be a canonical whole-disk `/dev/...` path discovered in the current inventory. Partitions, aliases, malformed paths, and ambiguous duplicate paths are rejected.
2. **Conservative eligibility.** Reject removable and read-only media, mounted disks or child partitions, swap-formatted descendants, active holders, malformed inventory, and disks below the minimum supported size.
3. **Stable identity.** Require a unique hardware serial or WWN and retain the kernel major/minor identity from the initial inventory.
4. **Fresh inventory before writes.** Immediately before every destructive partition or format command, re-run target validation, compare the kernel major/minor identity, and verify the current `/dev` node is still the expected block device. Before formatting, verify each partition node is still the expected partition number and its kernel sysfs parent is the selected whole disk. Any mismatch fails closed.
5. **Visible target review.** The UI displays the exact target model, path and capacity and requires a typed review phrase. The privileged engine independently requires an exact destructive confirmation bound to the target's stable identity.
6. **No implied authority.** A planner review receipt is not itself authorisation to write. The engine independently validates its configuration and confirmation.
7. **Least privilege.** Device-writing code remains separate from the desktop UI. Privileged access is restricted to the fixed installer-engine command and per-user staged configuration path; the UI must never run arbitrary commands as root.
8. **Explicit destructive phase.** Before writing, show the exact disk model, path, capacity, partition changes, and data-loss warning. Do not treat the review phrase as protection against a compromised live environment.
9. **Transaction and cleanup.** Track installer-owned mounts, clean them up on every exit path, remove staged sensitive configuration, and return a failure if cleanup cannot be verified. Never claim rollback can restore overwritten user data.
10. **Test before hardware.** Exercise the backend against disposable virtual disks. Include stale inventory, device renumbering, changed device nodes, duplicate identities, mounted descendants, swap signatures, read-only media, interrupted operations, and failed postcondition checks.

## Release gate

Comatozze OS must not be recommended for a physical clean-drive installation until all of the following are demonstrated:

- The real backend and its privilege boundary are reviewed.
- Destructive confirmation is bound to fresh disk identity and exact layout.
- Disposable virtual-disk installation tests pass under UEFI.
- GPT, EFI/FAT32, Btrfs subvolumes, generated fstab UUIDs and bootloader are verified.
- The installed system boots, reaches a usable graphical login, accepts a login, and boots again after reboot.
- Failure handling, mount cleanup, backup restore and recovery behavior are tested.
- A human has verified the installation flow on supported physical hardware.

Until these gates pass, describe the installer as **implemented but not yet release-validated**. Do not claim that the installer is safe for production hardware based only on unit tests or a live-ISO graphical boot test.
