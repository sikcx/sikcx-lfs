# Goon OS

**An experimental Arch-based, CachyOS-inspired Linux distribution.**

Goon OS is an independent project. The original Linux From Scratch experiment remains on `main`; the `cachyos-inspired` branch develops an Archiso-based desktop edition. Goon OS is not affiliated with CachyOS.

> Status: the Arch edition has an initial Archiso profile generator, a KDE-focused live package selection, static validation scripts, and design documents. It is not yet a finished installer or a boot-tested operating system.

## Arch edition quick start

Build from an Arch Linux or CachyOS host. Install `archiso` and `git`, clone the repository, and switch to `cachyos-inspired`.

Run the read-only host preflight:

```bash
bash scripts/check-arch-host.sh
```

Prepare a copied Archiso releng profile:

```bash
bash scripts/create-archiso-profile.sh
```

Run static checks:

```bash
bash scripts/validate-arch-profile.sh
```

Review `out/profile` before building. The ISO build is a separate, explicit operation:

```bash
sudo mkarchiso -v -w out/work -o out/iso out/profile
```

Boot-test only in a disposable virtual machine. A successful ISO build does not prove that hardware support, installation, upgrades, or recovery work.

## Architecture and roadmap

- [CachyOS-class Arch edition plan](docs/CACHYOS-INSPIRED-EDITION.md)
- [Performance and CPU compatibility policy](docs/PERFORMANCE-AND-COMPATIBILITY.md)
- [Release and VM test plan](docs/RELEASE-AND-TEST-PLAN.md)
- [Package-management architecture](docs/PACKAGE-MANAGEMENT.md)

The intended architecture is:

- Arch rolling-release base and native pacman/ALPM on the host.
- KDE Plasma Wayland as the initial desktop.
- A Goon-specific community recipe helper with a yay-like workflow, once implemented and security-reviewed.
- APT/dpkg only inside a separately managed Debian compatibility root; never share the host package database.
- Optional CachyOS kernel and repository integration only after signature, CPU compatibility, upgrade, and rollback testing.
- Generic x86-64 support remains available even if optimized CPU tiers are added.

## Current implementation status

Implemented in this branch:
- Archiso releng profile preparation script.
- KDE-oriented package selection with common graphics, desktop, firmware, storage, and peripheral utilities.
- Read-only build-host preflight script.
- Static profile validation script.
- GitHub Actions workflow for shell syntax and profile checks.
- Design documentation for performance policy, compatibility, release testing, and package-manager boundaries.

Not implemented yet:
- CachyOS repository configuration or kernel packages.
- Custom kernel build or CPU-tier package repositories.
- Graphical installer.
- Goon OS welcome/control-center application.
- yay-compatible community helper.
- Managed Debian APT compatibility environment.
- VM boot-test evidence or a stable ISO release.

## Original LFS work

The `main` branch retains the original LFS toolchain experiment and documentation. Do not run the LFS toolchain scripts as part of the Archiso build.

## Safety and development

Use disposable VMs and virtual disks for installer, filesystem, and bootloader development. Never test destructive disk operations on your everyday installation or data drive. Keep credentials, access tokens, and private keys out of Git.
