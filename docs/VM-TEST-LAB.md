# Comatozze OS disposable VM test lab

## Safety boundary

The QEMU installer lab creates exactly one fresh qcow2 file in a new output
directory and attaches that file as the only writable guest disk. The actual
ISO is attached read-only as a virtual CD-ROM. QEMU is never given a host block
device path. The disposable disk has the fixed serial
`COMATOZZE-QEMU-INSTALL-TEST`; the in-guest test agent refuses to continue
unless exactly one whole disk has that exact serial.

The destructive test agent is included in the live ISO but is inert unless the
VM supplies the exact opt-in fw_cfg token
`COMATOZZE-QEMU-INSTALL-TEST-v1`. It does not select a fallback disk. It calls
the same `installer_engine.install()` function used by the graphical
installer, rather than reimplementing the installation commands.

## Real UEFI installer integration test

Install the QEMU and OVMF packages, build the ISO, then run:

```bash
bash scripts/comatozze-qemu-installer-lab.sh /path/to/comatozze.iso \
  --output /tmp/comatozze-qemu-install-test --memory 4096
```

The lab:

1. Creates a new 32 GiB sparse qcow2 target and fresh writable OVMF variables.
2. Boots the actual ISO with OVMF UEFI, Secure Boot disabled, user-mode guest
   networking, and the uniquely serial-tagged target disk.
3. Opts into the test agent through QEMU fw_cfg. The agent waits for network
   DNS, identifies the test disk by exact serial, and invokes the real
   privileged installer engine.
4. Verifies GPT integrity and partition type codes, EFI FAT/VFAT, Btrfs,
   `@`, `@home`, `@log`, `@cache`, fstab subvolume entries, fstab UUIDs
   matching the actual partitions, and the UEFI GRUB loader.
5. Prepares a disposable-only LightDM autologin probe on the installed
   test disk, boots it twice under UEFI, and checks the journal for two
   successful PAM sessions for the test account across an actual reboot.
6. Captures a nonblank framebuffer screenshot after each verified login.

Artifacts include the disposable qcow2, OVMF variable store, installer serial
log, QEMU diagnostics, installed-boot serial log, two screenshots, and a result
report. The test never passes a host disk to QEMU.

The live installer test agent is only enabled by the exact fw_cfg token. Normal
boots do not receive that token and the agent exits without inspecting or
modifying disks. The test-only autologin configuration and service are written
only to the disposable installed disk, then removed by the second-boot probe.

## Validation boundary

The lab now contains an automated graphical-login and second-reboot check, but
the implementation is not considered proven until a real ISO run completes and
the CI job records both PAM session markers. Static tests and a successful ISO
build are not evidence that the guest login actually works. A nonblank
framebuffer alone is not equivalent to a successful login.

## Live ISO smoke test

The separate `scripts/comatozze-iso-smoke-test.sh` test boots the ISO and
checks live LightDM autologin, PAM session startup, graphical.target, and a
nonblank framebuffer. It does not run the installer and must not be substituted
for the installer integration lab.

## Evidence and release gates

A successful run is one component of the release evidence. It does not replace
physical-hardware testing, low-memory testing, failure injection, recovery
validation, or long-duration reliability tests. Preserve failed-run artifacts
and fix the underlying failure before treating a gate as passed.
