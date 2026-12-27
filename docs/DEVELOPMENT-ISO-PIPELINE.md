# Comatozze OS development ISO pipeline

The manually dispatched workflow `.github/workflows/build-iso.yml` builds a nightly/development ISO inside an Arch Linux container with Archiso installed. It runs the project build driver as an unprivileged builder account and grants passwordless sudo only for `mkarchiso`. It uploads the ISO, SHA-256 file, and JSON release manifest as a short-lived Actions artifact.

This workflow is a development build pipeline, not a stable release publisher. It does not create a GitHub Release, sign artifacts, publish a pacman repository, or install to a physical drive. Workflow artifacts expire after 14 days. Stable/testing release publication must wait for independently provisioned signing keys, trusted public-key distribution, signed package repositories, clean-drive installation tests, and boot/recovery validation.

Run it from the Actions tab using **Build Comatozze OS ISO (development)**. Supply a version label such as `0.1.0-dev`. The channel is intentionally fixed to `nightly` until the release gates are met.
