# Comatozze OS stability and release gates

## Stability objective

Comatozze aims for predictable, recoverable desktop operation. It is an Arch-derived rolling system, so it must not be described as more stable than Debian based on package choices, CI green checks, or a successful ISO build. Debian Stable benefits from a deliberately conservative release cadence; Comatozze must earn confidence through controlled updates, reproducible validation, recovery tests, and supported-hardware testing.

This document defines release gates. A gate marked **required** is not satisfied by a static test or a package being present.

## Release classes

- **Development:** may contain known regressions; never recommend for a user's primary machine.
- **Candidate:** frozen source and package snapshot, full automated gates running, no known release-blocking defects.
- **Stable:** all required gates below pass against the exact published artifact, with a published checksum, manifest, known limitations, and recovery instructions.

A branch head is not a release. Candidate and stable artifacts must be immutable and traceable to the exact source commit and package set used to build them.

## Required release gates

### 1. Build and artifact integrity
- Build from a clean, supported Arch build host using the documented build command.
- Run profile/package audits and all unit, shell, and Python regression suites.
- Verify ISO checksum and release manifest; reject missing, malformed, or mismatched metadata.
- Record source commit, package versions, build environment, and artifact SHA-256.
- Do not publish a stable artifact if any required job is skipped, cancelled, or inconclusive.

### 2. Boot and desktop
- Boot the exact candidate ISO in UEFI QEMU with Secure Boot disabled.
- Verify kernel reaches userspace, networking, display manager, autologin/login, and a rendered Plasma desktop.
- Capture serial logs and framebuffer evidence. A serial prompt alone is not a graphical-boot pass.
- Repeat cold boot at least three times. Test a low-memory profile separately and document the minimum supported memory.

### 3. Installer and disk safety
- Run the actual GUI/backend installer against a newly created disposable qcow2 disk only.
- Verify partition layout, filesystem UUIDs, mount configuration, bootloader entries, and installer cleanup.
- Reboot into the installed virtual disk, log in, and reboot a second time.
- Verify installer refuses unsupported firmware, Secure Boot, ambiguous disks, mounted targets, and unsafe layouts.
- Confirm no host block device is attached to the VM. Never use a physical disk as a CI fixture.
- Until this gate passes, the installer is experimental and physical installation is not supported.

### 4. Update and recovery
- Test full Arch package updates as a separate transaction from first-party Comatozze source updates.
- Test interrupted downloads, unavailable repositories, concurrent updater runs, disk-full conditions, invalid payloads, and failed backup restoration.
- Verify the system never reports success after a partial or failed update.
- Test backup integrity and restore into a disposable VM. Document what is and is not covered.
- Do not call per-file source rollback a whole-system transaction. A stable release needs a tested system recovery path for failed package/boot updates.

### 5. Hardware and desktop regression
- Maintain a documented hardware matrix for Intel, AMD, and NVIDIA graphics where supported.
- Verify actual driver binding, Vulkan/OpenGL renderer, video acceleration, display modes, suspend/resume, audio, networking, Bluetooth, and external displays on representative hardware.
- Gaming package presence is not proof of acceleration or game compatibility. Publish benchmark methodology and results only after repeatable tests.
- Explicitly list hardware and features not tested or not supported.

### 6. Reliability soak
- Run the candidate VM for at least 72 hours with normal desktop use, logs monitored for kernel oops, systemd failures, display-manager crashes, filesystem errors, and out-of-memory events.
- Run at least 20 install/boot/reboot cycles across the supported VM profiles without unexplained failures.
- No unresolved release-blocking defects, data-loss bugs, installer safety bugs, or update/recovery failures.
- Retain logs and test summaries for the exact candidate artifact.

## Severity and release policy

- **Blocker:** data loss, unsafe disk targeting, unrecoverable boot/update failure, privilege escalation, or a reproducible failure that prevents installation/login. Blocks all releases.
- **Critical:** major subsystem failure or widespread crash/regression. Blocks stable releases.
- **Major:** substantial but bounded defect with a documented workaround. Blocks stable release unless explicitly accepted and disclosed.
- **Minor:** cosmetic or low-impact issue. May ship with a tracked issue.

Any failed, skipped, cancelled, or unverified required gate keeps the artifact out of the stable channel. Fixes must add a regression test where practical and rerun the affected gates on the exact new commit/artifact.

## Current known status (2026-12-29)

- Utility and Arch edition/migration CI passed at commit `03146931d9862fab07a36e7287801aeb3079a0cc`.
- The development ISO build/graphical-boot workflow for that commit is queued; no result is claimed here.
- The current QEMU ISO smoke test covers live graphical startup only. It does not run the installer.
- Full disposable-VM installation, installed first boot/login/reboot, 72-hour soak, repeated-cycle testing, and representative physical hardware validation have not passed.
- The updater has per-file backup/rollback logic; it is not a whole-system transactional updater.

**Therefore Comatozze OS is experimental, not stable. Do not install it over a primary machine or any disk containing data until the installer and recovery gates are implemented and passed.**
