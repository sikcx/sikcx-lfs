# Comatozze OS release and test plan

No image should be called a release until it has passed the checks below. The current Archiso profile is an experimental live-image prototype.

## Static checks

- Validate package-list syntax and duplicates
- Run scripts/validate-arch-profile.sh
- Run tests/test-arch-profile-tools.sh and tests/test-comatozze-tools.sh
- Compile the GTK4 control center with python -m py_compile bin/comatozze-center.
- Run `bash -n` on project shell scripts.
- Run ShellCheck where available.
- Verify profile paths and required Archiso files.
- Resolve every package against the configured repositories in a clean build environment.

## Utility integration checks

- Confirm comatozze-pkg repository operations delegate to pacman.
- Confirm AUR builds are unprivileged and show PKGBUILD/install scripts before approval.
- Confirm comatozze-deb uses rootless Podman with no host bind mounts.
- Confirm CPU-tier detection falls back to generic x86-64.
- Confirm the CachyOS configurator refuses unsupported CPUs and keeps a pacman.conf backup.
- Confirm the GTK control center launches and its actions fail gracefully when optional services are unavailable.

## ISO checks

- Build using a pinned Archiso environment.
- Generate and verify the structured JSON release manifest, ISO checksum, package-profile digest, source commit, and build date.
- Verify detached minisign metadata with a public key provisioned independently of the artifact host; unsigned metadata is development-only.
- Verify the ISO checksum after copying it.
- Confirm that the live environment reaches a graphical session.
- Verify networking, audio, display scaling, keyboard layouts, and shutdown.

## VM matrix

Use disposable virtual machines and virtual disks only.

| Area | Required test |
|---|---|
| Firmware | UEFI boot; BIOS/CSM only if profile supports it |
| Graphics | Virtio/QXL fallback and basic desktop rendering |
| Networking | DHCP and NetworkManager |
| Audio | PipeWire playback through virtual audio |
| Storage | Live session sees virtual disk without modifying it |
| Installer | Dry-run/preflight and explicit target confirmation |
| Updates | Fresh install update and interrupted-update recovery |
| Boot | Main kernel and fallback kernel |
| Recovery | Snapshot/rollback workflow once implemented |

## Hardware coverage before stable release

Test on at least one supported Intel system, one AMD system, and an NVIDIA system if NVIDIA support is advertised. Record device IDs, kernel, driver, firmware, and test results. Do not claim universal hardware support from VM tests.

## Release channels

- **nightly** — automated build, may be broken.
- **testing** — manually validated VM image.
- **stable** — release checklist complete, signed packages, documented upgrade and recovery path.

The project must clearly label unfinished features. A successful ISO build alone does not prove that installation, upgrades, or hardware support work.
