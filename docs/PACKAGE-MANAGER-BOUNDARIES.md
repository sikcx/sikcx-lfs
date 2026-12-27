# Comatozze OS package manager boundaries

## Native system: pacman

The installed Comatozze OS system is Arch-based. Its only host package database is
pacman's local database, managed through libalpm. System updates, dependencies,
hooks, and file ownership remain under pacman's control. A graphical store or
CLI front end must use supported pacman interfaces, never edit its database.

## Community package helper

A future yay-compatible helper must:
- build PKGBUILDs as an unprivileged user;
- show PKGBUILDs and install scripts for review before building;
- never run makepkg as root;
- keep build dependencies and caches in documented locations;
- pass resulting packages to pacman for installation;
- label community-maintained packages as unaudited by Comatozze OS;
- never silently import third-party repositories or signing keys.

This is a design contract, not an implemented helper.

## Debian compatibility: isolated root only

APT and dpkg must not manage files in the host root filesystem. If Debian
compatibility is implemented, it will live in a separate root filesystem
managed by a container/runtime boundary.

Required safeguards:
- separate package database and filesystem root;
- no shared /usr, /etc, /var/lib/dpkg, or pacman database;
- explicit bind mounts, defaulting to no host-system mounts;
- no automatic execution of Debian maintainer scripts on the host;
- documented network, device, and privilege policy;
- clear UI distinction between native packages and software inside Debian;
- backup/export and reset support for the compatibility root.

APT compatibility is not binary package interoperability. A .deb must never
be handed to pacman, and a pacman package must never be handed to dpkg.

## Release gate

Do not advertise APT compatibility or a yay-compatible helper until automated
tests prove isolation, package lifecycle behavior, and recovery after failed
transactions. Native pacman operation remains the supported baseline.
