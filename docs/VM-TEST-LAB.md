# Comatozze OS disposable VM test lab

## Purpose

The VM lab creates disposable qcow2 fixtures for future installer integration tests. It is deliberately not an installer and does not launch QEMU. The repository includes a GTK wizard and a UEFI clean-disk installation engine, but neither has passed an end-to-end disposable-VM installation and first-boot test yet.

## Requirements

- Bash
- Python 3
- `qemu-img` (usually provided by the QEMU utilities package)

## Create fixtures

```bash
bash scripts/comatozze-vm-lab.sh --keep
```

The command creates five independently named images for UEFI, BIOS, interrupted-install, and recovery test scenarios, validates each image with `qemu-img check`, and writes a JSON manifest with image metadata hashes. By default it uses a temporary directory and removes it on exit. Pass `--keep` to retain a temporary directory; an explicitly supplied `--output` directory is retained automatically after success.

To choose a new output directory:

```bash
bash scripts/comatozze-vm-lab.sh --output /tmp/comatozze-vm-fixtures --keep --disk-size 8G
```

The output directory must not already exist and is retained after a successful run. If fixture creation fails, the partial directory is removed. The requested size is the virtual capacity; qcow2 images are sparse and initially consume much less physical storage.

## Safety boundary

- The script only creates regular files in a newly-created output directory.
- It does not enumerate, open, partition, format, mount, or modify host block devices.
- It does not start a VM or install an operating system.
- It never reuses an existing output directory.
- The manifest explicitly records that no host block devices were touched and no VM was started.

These fixtures are infrastructure for a later QEMU integration harness. They do not prove that the installer works. Before a real backend is introduced, add VM tests that verify partition tables, filesystem UUIDs, bootloader installation, first boot, interruption handling, and recovery against disposable images only.

## Verify fixtures

After retaining a fixture directory, verify its manifest, metadata hashes, image paths, qcow2 format, virtual capacities, and QEMU integrity checks:

```bash
python3 scripts/verify-comatozze-vm-lab.py /tmp/comatozze-vm-fixtures/manifest.json
```

The verifier rejects duplicate JSON keys, unexpected or duplicate scenarios, altered metadata, symlinked fixtures, path substitutions, and QEMU integrity failures. It is read-only and does not launch a VM.

## Bounded ISO runtime smoke test

Once an ISO has been built, run it in QEMU with a fresh disposable qcow2 guest disk:

```bash
bash scripts/comatozze-iso-smoke-test.sh /path/to/comatozze.iso \\
  --output /tmp/comatozze-iso-smoke --memory 4096 --seconds 90
```

The ISO is attached as a CD-ROM and its SHA-256 is checked before and after. QEMU uses software emulation (TCG), no host block devices are attached, and the test never runs an installer. The test requires the live serial login prompt, LightDM startup, a PAM autologin session for the live user, and a nonblank framebuffer screenshot. It retains the guest disk, serial log, QEMU log, screenshot, and result report in a new output directory. **This verifies only the live ISO boot and desktop startup:** it does not run the installer or prove that an installed system boots. A separate disposable-VM installation, reboot, login, network, and recovery test is still required.
