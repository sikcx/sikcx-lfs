# Goon OS — CachyOS-inspired Arch edition

This branch explores a new direction for Goon OS: an Arch-based, CachyOS-inspired desktop distribution. It is not a copy of CachyOS branding, and it is not affiliated with the CachyOS project.

## Architecture

- Arch Linux rolling-release base, assembled with Archiso.
- KDE Plasma Wayland desktop as the initial default.
- Native pacman/ALPM database for the host system.
- A Goon-specific community build helper with a yay-like workflow. It must build reviewed Goon recipes; AUR compatibility is not assumed.
- Debian APT/dpkg in a separately managed Debian root (container/chroot). APT must never install into the host root.
- Optional CachyOS repositories and kernel packages only after their official repository configuration, signing keys, CPU-tier selection, and upgrade behavior have been reviewed and tested.

## Why this is a separate branch

The existing `main` branch contains the LFS toolchain work. This branch keeps that work intact while prototyping an Archiso-based edition. Do not run the LFS toolchain scripts as part of the Archiso build.

## First milestone

Create a reproducible live ISO profile from the installed Archiso `releng` profile, add Goon OS branding and a KDE live desktop, and validate it in a disposable VM. This initial profile uses the standard Arch kernel until CachyOS repository integration is implemented and tested.

## Package manager boundaries

| Command | Intended scope |
|---|---|
| `pacman` | Native Goon OS / Arch-based host |
| `yay`-style helper | Community build recipes for Goon OS |
| `apt` / `dpkg` | Dedicated Debian compatibility root only |

Never point APT/dpkg at the live host filesystem. The package databases are separate and must remain separate.

## Build requirements

- x86_64 CachyOS or Arch Linux build host
- `archiso` package
- Git
- At least 20 GB free workspace recommended for ISO work
- Disposable VM for boot and installer testing

## Build

From the repository root:

```bash
bash scripts/create-archiso-profile.sh
```

The script creates `out/profile` from the host's installed Archiso releng profile. Review the generated profile before building. The ISO build itself is deliberately a separate, explicit command:

```bash
sudo mkarchiso -v -w out/work -o out/iso out/profile
```

The build command writes only to the repository's `out/` directory. Do not use this profile to repartition or install onto the everyday host.
