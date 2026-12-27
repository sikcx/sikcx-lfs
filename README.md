# Goon OS

**An experimental Arch-based, CachyOS-inspired Linux distribution.**

Goon OS is an independent project. The original Linux From Scratch experiment remains on main; the cachyos-inspired branch develops an Archiso-based desktop edition. Goon OS is not affiliated with CachyOS.

> Status: the Arch edition now has a KDE live profile, Goon OS package/diagnostics tools, a rootless Debian compatibility wrapper, CPU-tier detection, and an opt-in CachyOS repository configurator. It is still experimental and has not yet been proven as a bootable installer ISO.

## Build the live image

Build from an Arch Linux or CachyOS host with archiso installed:

~~~
bash scripts/check-arch-host.sh
bash scripts/validate-arch-profile.sh
bash scripts/check-package-resolution.sh
bash scripts/create-archiso-profile.sh
bash scripts/audit-archiso-profile.sh
sudo mkarchiso -v -w out/work -o out/iso out/profile
~~~

Review out/profile before the build. The build command writes only under the repository's out/ paths. Boot-test the ISO in a disposable VM before considering real hardware.

## Included Goon OS utilities

- goon-pkg: native pacman front end plus reviewed, unprivileged AUR source builds.
- goon-deb: isolated Debian stable container managed with rootless Podman; APT/dpkg never share the host package database.
- goonctl: system information, diagnostics, updates, and reversible power-profile selection.
- goon-detect-cpu-tier: reports generic, x86-64-v3, or x86-64-v4 CPU capability.
- goon-cachyos enable|disable: opt-in configuration of matching CachyOS optimized repositories after the official keyring and mirrorlists have been installed and reviewed.

The CachyOS repository configurator does not import keys, replace pacman, install kernels, or mass-migrate packages. Read docs/CACHYOS-INTEGRATION.md before enabling it.

## Package manager boundaries

- Pacman/ALPM is the only package manager for the host OS.
- AUR recipes are untrusted community build instructions; inspect the PKGBUILD and install scripts. Builds run as the normal user.
- Debian APT/dpkg run only inside the separate rootless Podman container.
- Never share host system directories or package databases between pacman and dpkg.

## Architecture and roadmap

- CachyOS-class Arch edition plan: docs/CACHYOS-INSPIRED-EDITION.md
- CachyOS repository and CPU integration: docs/CACHYOS-INTEGRATION.md
- Performance and CPU compatibility policy: docs/PERFORMANCE-AND-COMPATIBILITY.md
- Release and VM test plan: docs/RELEASE-AND-TEST-PLAN.md
- Package manager implementation: docs/PACKAGE-MANAGEMENT.md
- Package manager isolation boundaries: docs/PACKAGE-MANAGER-BOUNDARIES.md

## Still outstanding

- A fully configured graphical installer and safe disk-layout workflow.
- A Goon-branded graphical welcome/control-center application.
- CachyOS kernel integration and tested bootloader fallback entries.
- Actual CPU-optimized package builds (detection is implemented; optimized builds are not).
- Goon-owned signed package repositories and reproducible build infrastructure.
- Successful package resolution, ISO build, VM boot tests, and release artifacts.

## Original LFS work

The main branch retains the original LFS toolchain experiment. The Arch edition is developed separately on cachyos-inspired.

## Development safety

Use disposable VMs and virtual disks for installer, filesystem, and bootloader work. Never test destructive disk operations on your everyday installation or data drive. Keep credentials and signing secrets out of Git.
