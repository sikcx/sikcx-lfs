# Comatozze OS performance and compatibility policy

Comatozze OS aims for the performance-focused experience associated with CachyOS while remaining independently maintained and broadly bootable. Performance claims must be supported by repeatable measurements on named hardware.

## CPU compatibility tiers

The distribution must always retain a generic x86-64 repository and bootable recovery path.

Potential optimized build tiers:

- **generic x86-64** — mandatory baseline and fallback.
- **x86-64-v3** — published only for machines verified to support the complete v3 feature set.
- **x86-64-v4** — optional and never the only available build.
- **vendor-specific tuning** — separate packages only where upstream toolchains and maintainers can test them.

Do not select a repository tier from CPU brand strings or model names. Detect CPU feature flags at runtime and verify the full required feature set. A missing feature must select the generic tier, not attempt an optimized binary.

## Kernel strategy

Initial live media uses the standard Arch kernel. Later, evaluate CachyOS kernel packages and variants as an optional, signed integration. CachyOS documents multiple scheduler and architecture variants; those choices need hardware testing rather than being presented as universally faster.

Release requirements:

1. Keep a known-good fallback kernel installed.
2. Generate and verify initramfs images during package transactions.
3. Keep bootloader entries for fallback and recovery.
4. Test suspend/resume, Wi-Fi, graphics, audio, storage, and virtualization.
5. Do not remove the fallback kernel automatically during upgrades.

## Performance profiles

Ship a balanced default. Optional profiles may adjust supported system settings for desktop responsiveness, battery life, or sustained workloads.

Every profile must:

- Document each setting and its expected trade-off.
- Be reversible with one command or through the control centre.
- Avoid applying laptop-unfriendly power settings by default.
- Avoid claiming FPS or latency gains without reproducible benchmark data.
- Include a baseline comparison and tests on Intel, AMD, and (where applicable) hybrid systems.

## Build and release pipeline

- Build packages in clean Arch build environments.
- Record source revisions, build flags, and package checksums.
- Sign repository databases and packages.
- Promote packages from staging only after dependency and boot tests.
- Run install, upgrade, rollback, and recovery tests in disposable VMs.
- Keep ISO build artifacts separate from the user's host system.

## Current status

The first Archiso profile uses the standard Arch kernel and balanced power policy. It now configures bounded Zstandard zram plus conservative zram-aware memory reclaim defaults (`vm.swappiness=100`, `vm.page-cluster=0`, `vm.vfs_cache_pressure=50`). These are general low-memory responsiveness settings, not a substitute for hardware benchmarks. CPU feature detection, optimized repositories, kernel packaging, and user-selectable reversible performance profiles remain unimplemented.
