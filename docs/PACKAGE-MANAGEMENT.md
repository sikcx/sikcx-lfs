# Goon OS package-management architecture

Status: design proposal — not implemented yet.

Goon OS is being built from Linux From Scratch. LFS does not provide a package manager, so package management is a separate distribution-engineering project. Do not treat the names below as installed or working commands until their implementations and tests exist.

## Goals

- Keep official Goon OS packages in a signed, versioned native repository.
- Keep community packages in a separate repository with review and build policies.
- Provide a compatible community build workflow for a `yay`-style helper.
- Offer Debian package compatibility without allowing two package managers to silently overwrite one another's files.
- Track package ownership, versions, dependencies, and file conflicts.

## Proposed components

| Component | Intended role | Status |
|---|---|---|
| pacman / libalpm | Native package manager and package database | Planned |
| Goon OS core repository | Official packages | Planned |
| Goon OS community repository | Community-maintained packages | Planned |
| yay | Community build helper, if the Goon OS build tools support its expected interfaces | Compatibility work required |
| dpkg | Debian package database and installer inside an isolated compatibility root | Planned |
| APT | Repository/dependency frontend for that isolated dpkg environment | Planned |
| Goon OS ownership/compatibility registry | Cross-environment conflict reporting and policy | Design required |

## Important database rule

Pacman and dpkg do not share a native package database. Pacman uses ALPM metadata and package archives; APT is a frontend that relies on dpkg for installation and package state. A single shared database cannot safely replace those native databases.

Goon OS should therefore maintain separate native databases and use an additional ownership/compatibility registry to detect overlapping paths and incompatible dependencies. That registry is coordination metadata; it must not pretend to make pacman and dpkg interchangeable.

## Installation policy

1. The base Goon OS system is owned by pacman/ALPM.
2. Official and community pacman repositories remain distinct, with repository priority and signing policy documented.
3. A yay-compatible helper may build community recipes, but recipes must target Goon OS package versions and dependencies. The Arch User Repository must not be assumed compatible.
4. APT and dpkg run in a dedicated Debian compatibility root (for example, a managed chroot or container root). They must not install files over the native Goon OS root.
5. Shared host paths are exposed only through explicit, reviewed integration points. Never allow two package databases to claim ownership of the same live system path.
6. Package removal and upgrades must check reverse dependencies and file ownership before changing the filesystem.

## Repository layout proposal

- `goon-core`: signed packages maintained by the Goon OS project.
- `goon-community`: reviewed community packages.
- `goon-debian-compat`: Debian packages consumed only inside the isolated compatibility root.

Repository names and URLs are placeholders until infrastructure is created.

## Implementation phases

1. Define package metadata, versioning, signing keys, reproducible build expectations, and repository metadata.
2. Build and test pacman/libalpm against the Goon OS base system.
3. Implement safe package build tooling and verify whether yay can be adapted cleanly.
4. Implement the isolated Debian root and configure dpkg/APT to operate only inside it.
5. Add ownership/conflict reporting, integration tests, rollback strategy, and recovery documentation.
6. Test installs, upgrades, removals, interrupted transactions, and conflicting files in disposable virtual machines.

## Non-goals

- No shared mutable pacman/dpkg database.
- No direct APT installation into the native Goon OS root.
- No assumption that Arch packages or AUR recipes are binary/source compatible with Goon OS.
- No package-manager bootstrap during the early LFS toolchain stages.
