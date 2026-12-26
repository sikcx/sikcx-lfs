# CachyOS technology integration plan

Goon OS is an independent Arch-based project. “CachyOS-inspired” describes
the performance-oriented direction; it does not imply affiliation or that
CachyOS packages are already integrated.

## Current state

The branch prepares an Archiso releng profile and selects a KDE live
environment. It does not yet configure CachyOS repositories, import signing
keys, ship a CachyOS kernel, or enable CPU-specific package repositories.

## Integration stages

### 1. Reproducible baseline

- Keep the generic Arch x86-64 package set bootable.
- Record exact repository configuration and package versions per build.
- Verify package signatures through the package manager's normal trust model.
- Keep a known-good generic kernel and initramfs as recovery choices.

### 2. Repository and signing review

Before enabling a third-party repository:
- document its owner, URL, supported architectures, and update policy;
- verify signing-key fingerprints against independently published docs;
- never disable signature checking or use TrustAll;
- pin repository configuration in source control and review changes;
- test clean installation and rollback in disposable virtual machines.

No repository or key is enabled by this document.

### 3. Kernel variants

Introduce variants only after a baseline VM boot test exists. Every variant
needs matching headers where required, a valid initramfs, module-signing
policy, and a documented fallback kernel. Kernel changes must be reversible.

### 4. CPU optimization

The generic x86-64 build remains mandatory. Select optimized package sets
only after reliable CPU feature detection. Never install optimized packages
on unsupported hardware. Build separate artifacts and test on matching CPUs.

### 5. Performance claims

Publish repeatable benchmark methods and raw results. Compare equivalent
software versions, power profiles, graphics settings, and hardware. Avoid
claims of superiority without reproducible evidence.

## Acceptance criteria

- clean VM installation and boot;
- fallback kernel boot;
- package signature verification;
- upgrade and rollback test;
- generic CPU fallback test;
- hardware compatibility matrix;
- published build manifest and checksums.

Until these gates pass, this remains an experimental Archiso profile.
