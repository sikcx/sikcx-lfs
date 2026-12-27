# Comatozze OS build plan and hand-off

Comatozze OS is a custom Linux From Scratch distribution project. This repository is a guided LFS project scaffold, not a precompiled operating system. A complete LFS build must be performed on a real Linux host or inside a Linux VM; GitHub's repository API cannot compile the target system or produce a bootable image.

## Recommended route

1. Create a new x86_64 virtual machine with a disposable virtual disk. Keep your normal OS and data outside the VM.
2. Install a supported Linux host distribution in that VM, or follow the project's explicitly documented host workflow.
3. Read the current official LFS book: https://www.linuxfromscratch.org/lfs/
4. Select one book variant (systemd or SysV) and use that same edition for every chapter.
5. Run `scripts/check-host.sh` as your normal user. Compare its output with the book's complete host requirements; this script is a quick check, not a substitute for the book.
6. Edit `lfs.conf` to record your choices, then run `scripts/init-workspace.sh`.
7. Follow the book's chapters in order. Do not run commands from this repository as root unless the official book explicitly requires a particular command to be run with elevated privileges.
8. Take VM snapshots before partitioning, entering chroot, installing the kernel, and configuring the bootloader.
9. Boot the finished base system in the VM and verify that it starts reliably.

## Why there is no one-click full build script

LFS is intentionally a book-driven build. Commands, package versions, checksums, patches, and host requirements are tied to the exact book release. A generic script that guesses these details could create a broken system or damage the host. This repository therefore starts with safe inspection and workspace preparation, then uses the official book as the authoritative build procedure.

## Stop point: Comatozze OS customization

Stop after the minimal base system boots successfully. Do not install a desktop or large collection of optional software yet.

At that point edit:

- `customize/PROFILE.md` — Comatozze OS identity and system direction.
- `customize/packages.txt` — planned software and package groups.
- `customize/THEMES.md` — visual style, colours, icons, fonts, and boot appearance.
- `docs/PACKAGE-MANAGEMENT.md` — planned package ecosystem and implementation constraints.

Then use the matching BLFS book for optional packages: https://www.linuxfromscratch.org/blfs/

## Safety

- Use a VM and disposable virtual disk for partitioning and bootloader work.
- Never guess a disk name such as `/dev/sda`; identify the VM disk using the host's tools and verify it before following the book.
- Do not run destructive disk commands copied from chat without understanding and checking the target.
- Keep secrets, passwords, private keys, and tokens out of this repository.
