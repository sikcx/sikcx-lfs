# Goon OS

**An experimental Arch-based, CachyOS-inspired Linux distribution.**

Goon OS is an independent project. The original Linux From Scratch experiment remains on `main`; the `cachyos-inspired` branch develops an Archiso-based desktop edition. Goon OS is not affiliated with CachyOS.

> Status: this branch has an Archiso profile generator, KDE-focused package selection, read-only validation tools, CI checks, and architecture documentation. It is not yet a finished installer or a boot-tested operating system.

## Arch edition quick start

Build from an Arch Linux or CachyOS host. Install `archiso` and `git`, clone the repository, and switch to `cachyos-inspired`.

Run the read-only host preflight and static checks:

```bash
bash scripts/check-arch-host.sh
bash scripts/validate-arch-profile.sh
```

Check package names against the host's already-cached sync databases. This does not refresh databases or install anything:

```bash
bash scripts/check-package-resolution.sh
```

Prepare a copied Archiso releng profile and audit the copy:

```bash
bash scripts/create-archiso-profile.sh
bash scripts/audit-archiso-profile.sh
```

Review `out/profile` before building. The ISO build is a separate, explicit operation:

```bash
sudo mkarchiso -v -w out/work -o out/iso out/profile
```

Inspect the artifact and write a SHA-256 release manifest:

```bash
bash scripts/verify-iso.sh out/iso/goon-os.iso
bash scripts/create-release-manifest.sh out/iso/goon-os.iso
```

Boot-test only in a disposable virtual machine. A successful ISO build does not prove that hardware support, installation, upgrades, or recovery work.

## Architecture and roadmap

- [CachyOS-class Arch edition plan](docs/CACHYOS-INSPIRED-EDITION.md)
- [CachyOS technology integration gates](docs/CACHYOS-INTEGRATION.md)
- [Performance and CPU compatibility policy](docs/PERFORMANCE-AND-COMPATIBILITY.md)
- [Release and VM test plan](docs/RELEASE-AND-TEST-PLAN.md)
- [Package-management architecture](docs/PACKAGE-MANAGEMENT.md)
- [Package-manager isolation boundaries](docs/PACKAGE-MANAGER-BOUNDARIES.md)

The intended architecture is:
- Arch rolling-release base and native pacman/ALPM on the host.
- KDE Plasma as the initial desktop.
- A Goon-specific community recipe helper with a yay-like workflow, once implemented and security-reviewed.
- APT/dpkg only inside a separately managed Debian compatibility root; never share the host package database.
- Optional CachyOS kernel and repository integration only after signature, CPU compatibility, upgrade, and rollback testing.
- Generic x86-64 support remains available even if optimized CPU tiers are added.

## Current implementation status

Implemented in this branch:
- Archiso releng profile preparation script.
- KDE-oriented package selection.
- Read-only build-host preflight and static profile validation.
- Cached package-name resolution checker for Arch build hosts.
- Generated-profile audit and ISO artifact inspection/checksum scripts.
- Release artifact manifest generator.
- Unprivileged, offline tests for package-resolution and profile-audit helpers.
- GitHub Actions workflow for shell syntax and offline helper tests.
- Documentation for performance policy, release testing, CachyOS integration gates, and package-manager isolation.

Not implemented yet:
- CachyOS repository configuration, signing-key integration, or kernel packages.
- Custom kernel build or CPU-tier package repositories.
- Graphical installer or welcome/control-center application.
- yay-compatible community helper.
- Managed Debian APT compatibility environment.
- Verified package-resolution results, successful ISO build, VM boot-test evidence, or stable ISO release.

## Original LFS work

The `main` branch retains the original LFS toolchain experiment and documentation. Do not run the LFS toolchain scripts as part of the Archiso build.

## Safety and development

Use disposable VMs and virtual disks for installer, filesystem, and bootloader development. Never test destructive disk operations on your everyday installation or data drive. Keep credentials, access tokens, and private keys out of Git.
