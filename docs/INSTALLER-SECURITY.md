# Comatozze OS installer safety contract

## Current implementation boundary

The installer planner is read-only. It may inspect an `lsblk` JSON snapshot and produce a proposed layout. It must not partition, format, mount, alter firmware boot entries, install a bootloader, or write to a target device.

A dry-run plan is not an installation command. A review receipt is not authorisation to perform destructive operations.

## Required invariants

1. **Whole disks only.** A target must be a canonical `/dev/...` whole-disk path discovered in the current inventory. Partitions, aliases, malformed paths, and ambiguous duplicate paths are rejected.
2. **Conservative eligibility.** Reject removable and read-only media, mounted disks or child partitions, swap-formatted descendants, malformed inventory, and disks below the minimum planning size.
3. **Fresh inventory.** Every plan records a SHA-256 fingerprint of the complete canonicalised inventory JSON. Before a review can be recorded, the current inventory must match that fingerprint. Any change requires a new scan and a new plan.
4. **Visible target review.** The reviewer must type the exact phrase derived from the selected device path and byte capacity. This is a human review check, not a security boundary against a compromised UI.
5. **No implied authority.** Review receipts always set `destructive_operations_authorized: false`. No function in the planner can authorise writes.
6. **Fail closed.** Invalid input, unknown fields where validation is required, stale state, duplicate devices, or inconsistent target details must stop the operation rather than guess.
7. **Least privilege.** A future installer backend must keep device-writing code separate from the desktop UI. Privileged access must be narrowly scoped to a small audited helper; the UI must never run arbitrary commands as root.
8. **Explicit destructive phase.** A future real installer must require a separate final confirmation after displaying the exact disk model, path, capacity, partition changes, and data-loss warning. Review of a dry-run plan must never be reused as that confirmation.
9. **Transaction and recovery.** Before any future write, persist a transaction record outside the target disk where possible. Record each completed phase, verify postconditions, and stop safely on errors. Never claim rollback can restore overwritten user data.
10. **Test before hardware.** Exercise the future backend against disposable virtual disks in automated tests. Include stale inventory, device renumbering, duplicate paths, mounted descendants, swap signatures, read-only media, interrupted operations, and failed postcondition checks.

## Release gate

Comatozze OS must not advertise a working clean-drive installer until all of the following are demonstrated:

- A real backend exists and is independently reviewed.
- Destructive confirmation is bound to a fresh device identity and exact layout.
- Disposable virtual-disk install tests pass for supported firmware modes.
- Bootloader installation and first boot are verified in virtual machines.
- Failure handling and recovery behavior are tested.
- A human has verified the install flow on supported physical hardware.

Until then, the product must describe the installer as a **read-only planning prototype**. Do not enable a destructive execution path merely to make the interface appear complete.
