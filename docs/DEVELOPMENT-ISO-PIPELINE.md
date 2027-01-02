# Comatozze OS development ISO pipeline

The manually dispatched workflow `.github/workflows/build-iso.yml` builds a nightly/development ISO inside an Arch Linux container with Archiso installed. It runs the project build driver as an unprivileged builder account. The builder's sudoers entry permits only the `/usr/bin/mkarchiso` executable; it does not grant general passwordless root access. The workflow validates the version label, verifies the generated JSON manifest and ISO checksum, and uploads the ISO, checksum, and manifest as a short-lived Actions artifact.

The workflow is deliberately a development build pipeline, not a stable release publisher. It does not create a GitHub Release, sign artifacts, publish a pacman repository, or install to a physical drive. Workflow artifacts expire after 14 days. A successful build and checksum verification prove artifact integrity, not that the image boots or installs.

Run it from the Actions tab using **Build Comatozze OS ISO (development)**. Supply a version label such as `0.1.0-dev`. The channel is intentionally fixed to `nightly`; this workflow cannot publish testing or stable releases.

## What the workflow verifies

- Version labels match the release-manifest character policy.
- The build runs as an unprivileged account.
- The account receives sudo permission only for the Archiso build executable.
- Exactly one ISO, checksum, and manifest are produced.
- The manifest's referenced ISO and package-profile digests match their files.
- The ISO checksum file validates against the generated ISO.
- The artifact is uploaded only after all preceding checks pass.

## Remaining release gates

Stable/testing release publication must wait for independently provisioned signing keys, trusted public-key distribution, signed package repositories, clean-drive installation tests, first-boot validation, and boot/recovery validation. Signing secrets must never be committed to Git or printed in ordinary CI logs.
