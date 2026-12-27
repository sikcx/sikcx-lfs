# Comatozze OS: build and test quickstart

This is the fastest supported path to create a live ISO and run it in a disposable VM. It does **not** install Comatozze onto your computer.

## On an Arch Linux or CachyOS build host

Install the build and VM tools using the repository helper. It is a dry run by default and does not modify the host: 

```bash
bash scripts/setup-arch-test-host.sh
```

When its package list looks right, explicitly install the prerequisites:

```bash
bash scripts/setup-arch-test-host.sh --install
```

The helper supports Arch Linux and CachyOS, asks before installing, and uses pacman for these packages: `archiso`, `git`, `python`, `rsync`, `qemu-system-x86`, and `qemu-img`. It does not change boot settings, partitions, or install Comatozze to a disk.

The required commands are:

- `mkarchiso` (Archiso build tools)
- `pacman`, `sudo`, `git`, `python3`, `sha256sum`
- `qemu-system-x86_64`, `qemu-img`, and GNU `timeout`

If you already have the repository checked out, update it first:

```bash
git pull --ff-only origin cachyos-inspired
```

Then build and test in one command:

```bash
git clone --branch cachyos-inspired https://github.com/sikcx/sikcx-lfs.git
cd sikcx-lfs
bash scripts/test-comatozze-live.sh --build --seconds 120 --output /tmp/comatozze-first-boot
```

The build may take a while and asks for sudo only when invoking mkarchiso. It checks package resolution unless explicitly skipped. The VM uses software emulation and can be slow.

## Test an ISO you already built

```bash
bash scripts/test-comatozze-live.sh --iso out/iso/comatozze-*.iso --seconds 120 --output /tmp/comatozze-first-boot
```

Use the exact ISO filename if your shell does not expand the wildcard to one file.

## What this test proves

- QEMU can open the ISO as a CD-ROM and stays running for the configured test window.
- A fresh disposable qcow2 guest disk is created and passes `qemu-img check`.
- The ISO hash is unchanged by the test.
- Logs and a result report are retained in the new output directory.

## What it does not prove

The bounded smoke test does not confirm that Linux reached a login prompt, KDE Plasma started, hardware works, or the installer can install an operating system. Review `serial.log` and `qemu.log`, then manually inspect the guest in a VM before calling the live image boot-tested. The current installer remains a read-only planning prototype. Do not select a real disk or attempt a physical installation.
