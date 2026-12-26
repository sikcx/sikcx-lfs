# sikcx-lfs

A personal **Linux From Scratch (LFS)** build project. This repository is the project guide and customization hand-off point; it does not claim to contain a completed operating system yet.

The goal is to build a minimal, bootable x86_64 Linux system by following the official LFS book, then pause at the point where you can choose the system's identity, packages, defaults, and desktop experience.

## Important

LFS is a manual, version-specific build process. Use the official book as the source of truth and follow its chapters in order. Do not mix commands from different book versions: package versions, patches, checksums, and instructions change.

- Official book: https://www.linuxfromscratch.org/lfs/
- LFS support and errata: https://www.linuxfromscratch.org/
- BLFS (for adding software after the base system): https://www.linuxfromscratch.org/blfs/

## Intended starting target

- Architecture: x86_64
- Base: Linux From Scratch
- Init system: choose the matching LFS book variant (systemd or SysV)
- Build environment: an existing Linux installation with the required host tools
- Result: a minimal bootable system, ready for personal customization

Check the current LFS book's host requirements before starting. A virtual machine is recommended for the first build so the new system cannot accidentally overwrite your everyday installation.

## Build outline

1. Read the current LFS book's introduction and host-system requirements.
2. Prepare a dedicated partition or virtual disk and a clean build directory.
3. Create the LFS user and set the environment exactly as the book specifies.
4. Download and verify the book's package sources and patches.
5. Build the temporary toolchain.
6. Enter the chroot environment and build the base system.
7. Configure the kernel, boot scripts/services, networking, and bootloader using the book.
8. Boot the new system in a VM and verify that it works.
9. **Stop here: this is the customization hand-off point.** Decide what kind of system you want before adding optional software.

Do not copy/paste an entire chapter as one giant shell command. Read each section, verify its prerequisites, and check each build result before moving on.

## Your customization hand-off

Once the base system boots, customize it in layers:

### 1. Give the system an identity

Choose:
- Distribution name and version
- Hostname
- Default shell and command-line tools
- Login banner, issue text, and MOTD
- Default locale, keyboard layout, timezone, and fonts

### 2. Choose the software

Use the LFS book for the base system and the BLFS book for additional software. Make a deliberate package list.

Possible directions:
- Minimal server: SSH, firewall tools, monitoring, and a small set of admin utilities
- Lightweight desktop: Xorg or Wayland, a window manager, terminal, network manager, and audio
- Full desktop: a desktop environment, display manager, browser, office tools, and accessibility utilities
- Development system: compilers, Git, debuggers, language toolchains, and editors

### 3. Configure hardware and services

Add only what the target machine needs:
- Firmware and hardware support
- Graphics and input drivers
- Networking and Bluetooth
- Audio
- Printing, storage, and power management

### 4. Make it reproducible

Keep your decisions in this repository:
- `config/` — system configuration files and documented choices
- `packages.txt` — packages you choose to install
- `scripts/` — small, reviewed helper scripts
- `notes/` — build notes, tested hardware, and known issues

Never store passwords, private keys, access tokens, or other secrets in Git.

## Suggested customization checklist

- [ ] Pick the system name and version
- [ ] Pick systemd or SysV (matching the book used for the build)
- [ ] Pick shell and command-line utilities
- [ ] Pick networking and audio stack
- [ ] Pick graphics stack and desktop/window manager, if wanted
- [ ] Pick applications
- [ ] Add hardware-specific firmware and drivers
- [ ] Document every package and configuration change
- [ ] Test boot, networking, updates, and recovery in a VM

## Safety notes

- Build in a VM first and take snapshots at major milestones.
- Use a dedicated virtual disk or partition. LFS commands can destroy data if pointed at the wrong device.
- Verify downloaded source archives against the checksums provided by the exact LFS book version.
- Do not run build commands as root unless the book explicitly requires it.
- Keep a copy of the working host system and recovery media available.

## Project status

**Current stage:** Documentation scaffold / ready to begin the LFS build.

**Not yet included:** compiled toolchain, kernel, root filesystem, bootloader, installer, or a bootable ISO.

The next milestone is to complete the official LFS base-system build, boot it in a VM, and then return here to make the customization choices above.
