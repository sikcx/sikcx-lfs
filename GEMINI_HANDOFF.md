# Gemini handoff — Comatozze OS

**Repository:** `sikcx/sikcx-lfs`  
**Working branch:** `cachyos-inspired`  
**Last verified baseline:** commit `804c27631f32d375b283cbf940e165886f22a9b2`  
**Date written:** 2026-12-29

Gemini: treat this file as the task brief. Your job is to make Comatozze OS materially more reliable and installable, not to inflate the feature list or claim success without evidence.

## Mission

Bring Comatozze from an experimental Arch-based development ISO toward a dependable, testable desktop OS. Prioritise boot reliability, installer safety, installed-system startup, update integrity, recovery, and regression coverage. Keep the KDE desktop and the existing Comatozze identity. Avoid unrelated redesigns while critical boot/install defects remain.

## Start here — verify before changing anything

1. Confirm the current branch and working tree. Do not overwrite or discard existing user changes.
2. Read the current README and these project documents:
   - `docs/VM-TEST-LAB.md`
   - `docs/INSTALLATION-AND-UPDATES.md`
   - `docs/DEVELOPMENT-ISO-PIPELINE.md`
   - `docs/CACHYOS-INSPIRED-EDITION.md`
   - `docs/PERFORMANCE-AND-COMPATIBILITY.md`
3. Inspect the current GitHub Actions runs for the latest commit on `cachyos-inspired`. The baseline had two successful validation workflows and one ISO build/graphical-boot workflow pending when this brief was written. Do not assume it is still pending; fetch the current status and inspect failed job logs.
4. Read the current installer and ISO boot implementation before editing:
   - `lib/comatozze/installer_engine.py`
   - `lib/comatozze/installer_plan.py`
   - `scripts/create-archiso-profile.sh`
   - `scripts/comatozze-iso-smoke-test.sh`
   - `scripts/comatozze-vm-lab.sh`
   - `tests/test-comatozze-installer-engine.py`
5. Review public progress issue #1: https://github.com/sikcx/sikcx-lfs/issues/1

## Priority work

### P0 — make the live ISO boot reliably

- Establish the actual current LightDM/graphical boot result from CI logs, not assumptions.
- If it fails, identify the first causal error in the boot log and fix the root cause.
- Add a regression test for the exact failure.
- Ensure the live user receives a usable graphical session, correct permissions, working input, and network UI.
- Keep a serial-console/recovery path so a failed graphical session remains diagnosable.
- Do not call the ISO boot fixed until the QEMU graphical smoke test passes on the latest commit.

### P1 — implement real disposable-VM installer testing

The current `scripts/comatozze-vm-lab.sh` creates qcow2 fixtures only; it does not launch QEMU or install the OS. Replace this gap with a safe, automated integration harness that uses only newly created disposable qcow2 files.

Test at minimum:
- UEFI clean install onto a newly created virtual disk.
- Partition table, EFI system partition, Btrfs filesystems/subvolumes, and generated fstab.
- Bootloader installation and UEFI boot from the installed virtual disk.
- First boot, LightDM/Plasma login, system services, and networking where the test environment supports it.
- Reboot and second boot.
- Failure handling and cleanup after an interrupted or failed install.
- Installer refusal cases: missing/ambiguous disk identity, mounted target, active holders/swap, undersized disk, Secure Boot enabled or unverifiable, non-UEFI boot, pre-existing `/mnt` mount, and mismatched destructive confirmation.

Safety requirements:
- Never attach host physical disks to the test VM.
- Never run installer integration tests against `/dev/sd*`, `/dev/nvme*`, or any host block device.
- Generate a fresh qcow2 file in a new test output directory and verify its path/type before use.
- Add strict timeouts, QEMU process cleanup, logs, screenshots/serial capture, and a clear machine-readable result.
- Test that cleanup only removes files created by the harness.
- Do not silently skip a failed test and report overall success.

### P2 — installer correctness and recovery

Audit the full destructive install path and harden it:
- Revalidate target identity immediately before destructive operations.
- Make partition naming robust for supported device types.
- Ensure every mount is tracked and reliably cleaned up on every failure path.
- Verify pacstrap/chroot configuration, locale, timezone, user creation, sudoers permissions, services, bootloader and fstab.
- Check that installed packages and copied Comatozze files are present and executable.
- Make failures actionable and preserve logs.
- Do not add disk encryption, dual boot, legacy BIOS, RAID, or partition-preservation claims unless implemented and tested end-to-end.
- Keep destructive confirmation explicit and tied to the selected disk identity.

### P3 — updates and system maintenance

Audit the update flow for interrupted transactions, stale locks, partial downloads, mirror failures, and recovery instructions. Clearly distinguish Arch package updates from Comatozze project updates. Do not introduce a silent or automatic destructive updater. Add a preflight, clear summary, user confirmation, and post-update health checks. Do not claim atomic rollback unless it is implemented and verified.

### P4 — hardware and gaming compatibility

- Keep sensible generic x86-64 compatibility; do not require newer CPU instruction tiers for the base system.
- Verify Intel graphics packages and Mesa/Vulkan/VA-API detection.
- Keep AMD/NVIDIA paths documented and fail gracefully when optional hardware is absent.
- Preserve correct DirectX compatibility descriptions: DXVK is normally supplied through compatible Proton/Wine runtime paths for D3D9/10/11; VKD3D-Proton handles D3D12 through compatible Proton/Wine runtime paths.
- Do not claim FPS improvements without reproducible benchmarks. Do not add unsafe CPU/GPU overclocking defaults.
- Consider the low-memory live environment: test on 2–4 GiB VM profiles and avoid making 8 GiB laptops OOM during startup.

## Working rules

- Work on `cachyos-inspired`; confirm branch before every push.
- Inspect the repository's existing conventions and reuse existing scripts/tests.
- Make focused changes with regression tests. Prefer fixing the root cause over adding workarounds.
- Run relevant tests locally, then run the full available validation suite.
- Build the ISO locally from source on an Arch/CachyOS build host when possible. Do not rely on or recommend downloading GitHub Actions artifacts as the user's build workflow.
- Never install onto a real computer or host disk as part of testing. Physical hardware validation must be a separate, explicitly approved step after disposable-VM tests pass.
- Do not delete build directories, backups, user data, or untracked files unless the user explicitly asks.
- Do not add pirated-game support, DRM circumvention, HWID spoofing, or security bypasses.
- Do not make broad claims such as "bug-free", "better than every distro", or "10,000x faster". Report measurable results and known limitations.
- Do not mark a test complete unless it actually ran and passed. Separate static checks, unit tests, ISO build, live graphical boot, installer VM test, and physical-hardware test in reports.
- Keep changes committed and pushed to the stated branch when credentials and repository access permit. If blocked, provide exact patch/commands and state the blocker.

## Definition of done

A change is done only when:
1. The bug or requirement is described precisely.
2. A regression test exists where practical.
3. Relevant tests pass and their output is recorded.
4. The ISO builds successfully.
5. The live ISO boots to a working graphical session in QEMU.
6. A fresh disposable UEFI VM installs, boots, logs in, and reboots successfully before the installer is described as validated.
7. Documentation and public issue #1 accurately reflect what passed, what failed, and what remains untested.

## Required final report from Gemini

At the end of each work session, report:
- Branch and starting/ending commit SHA.
- Files changed and why.
- Exact commands/tests run and pass/fail counts.
- Latest workflow run links and conclusions.
- Whether ISO build, graphical boot, VM installation, first boot, and reboot each passed (list them separately).
- Known remaining blockers and risks.
- Never report a test as passed based only on code inspection.

**First task:** verify the latest CI status for commit `804c27631f32d375b283cbf940e165886f22a9b2`, inspect the ISO boot logs, and either confirm the graphical boot fix with evidence or fix the actual remaining failure. Then move to the disposable-VM installer harness. Do not start feature expansion until these gates are green.
