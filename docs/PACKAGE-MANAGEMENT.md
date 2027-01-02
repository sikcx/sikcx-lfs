# Comatozze OS package-management architecture

Status: native package helper and isolated Debian container wrapper implemented on the experimental Arch branch; project-owned repositories and a signed package build pipeline are not implemented.

## Native system: pacman / ALPM

The installed Comatozze OS system uses pacman's local database as the single owner of host packages. comatozze-pkg provides a small front end for repository search, package information, install, remove, and full upgrades. All host transactions are delegated to pacman; the helper does not write package database files itself.

## Community packages: AUR source builds

comatozze-pkg aur-search, aur-info, and aur-install provide an explicitly community-maintained source-build path.

- AUR checkouts are restricted to the canonical https://aur.archlinux.org/<package>.git origin.
- The helper displays the complete PKGBUILD and any .install scripts before asking for the exact word BUILD.
- makepkg runs as the unprivileged user and never as root.
- The source checkout and build directory are retained for inspection.
- Dependency installation is delegated to makepkg/pacman after review.

AUR recipes are not official Comatozze OS packages, are not audited by Comatozze OS, and may contain malicious or unsafe build instructions. Review them yourself; a review prompt is not a guarantee of safety. Arch AUR recipes may also be incompatible with future Comatozze OS-specific package versions.

## Debian compatibility: rootless Podman container

comatozze-deb manages a Debian stable container using rootless Podman. It supports create, start, stop, status, shell, apt-get, install, export, and reset.

The wrapper deliberately:
- creates a separate container filesystem and dpkg database;
- mounts no host directories or devices;
- does not use privileged mode or host networking;
- runs APT as root only inside Podman's container user namespace;
- requires an explicit DELETE confirmation before reset;
- refuses to overwrite an existing export file.

This is a containerized Debian environment, not direct execution of .deb packages on the host. Software installed inside it is not automatically integrated into the KDE desktop. Users should avoid adding host bind mounts without understanding the security boundary.

## Performance controls

comatozzectl performance reports power profiles and comatozzectl performance set selects a power-profiles-daemon mode when the daemon is installed and active. This is a reversible power policy, not a CPU overclock or a guarantee of higher performance.

comatozze-cpu-tier reports generic x86-64, x86-64-v3, or x86-64-v4 capability based on Linux CPU flags. The generic package set remains mandatory. The detector does not compile optimized packages or prove that a third-party repository is safe.

## Repository ownership and future work

The future Comatozze OS core repository must use signed packages, versioned metadata, reproducible build records, and staged promotion. Community packages must remain separately identified. A future ownership/conflict registry may report overlapping paths, but it must not pretend that pacman and dpkg are interchangeable.

## Rules

1. Pacman owns the host operating system.
2. AUR source builds are untrusted community inputs and run as the normal user.
3. APT/dpkg operate only inside the isolated Debian container.
4. Never share /usr, /etc, /var/lib/dpkg, or /var/lib/pacman between environments.
5. Never install a .deb into the host root or a pacman package into the Debian root.
6. Test installs, upgrades, removals, interrupted transactions, and recovery in disposable VMs before release.
