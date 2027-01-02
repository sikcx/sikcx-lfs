# CachyOS technology integration plan

Comatozze OS is an independent Arch-based project. “CachyOS-inspired” describes its performance direction; it does not imply affiliation.

## Current implementation

- A CPU feature detector reports generic x86-64, x86-64-v3, or x86-64-v4.
- An opt-in configurator can add the matching CachyOS v3/v4 repository stanzas after checking that the CachyOS keyring and relevant mirrorlist are already installed.
- The configurator backs up /etc/pacman.conf, inserts a Comatozze-managed include, and has a disable path.
- It does not import keys, download package files, replace pacman, refresh databases, migrate packages, or install a CachyOS kernel.
- Generic CPUs remain on the generic Arch repositories.

## Enabling optimized repositories

First read the current official CachyOS documentation, including CPU compatibility, repository setup, and signing-key guidance:

https://wiki.cachyos.org/features/optimized_repos/

Do not use the repository configurator until the official CachyOS keyring and matching mirrorlist package have been installed and their signing trust reviewed. The expected signing key ID documented by CachyOS is F3B607488DB35A47.

Then inspect the detected CPU tier:

~~~
comatozze-detect-cpu-tier
~~~

Only x86-64-v3 and x86-64-v4 tiers are eligible for the corresponding optimized repositories. The generic tier must remain on generic Arch packages.

Enable or disable the Comatozze-managed repository include explicitly:

~~~
comatozze-cachyos enable
comatozze-cachyos disable
~~~

Enabling changes pacman configuration only. It does not automatically replace installed packages. Review the generated configuration and backup before running any system update. Never use an automated mass package-replacement command as part of initial testing.

The configurator deliberately does not add the general [cachyos] repository, because the official documentation warns that it supplies a CachyOS-specific pacman build. It also does not install kernels or switch package architecture automatically.

## Kernel integration

The live profile now includes generic linux and linux-lts kernels plus their headers. This provides a baseline and LTS fallback. CachyOS kernel packages remain a later opt-in integration after repository trust, initramfs, bootloader entries, and rollback tests have been proven in disposable VMs.

## Acceptance gates

- Clean VM install and boot on generic x86-64.
- Correct v3/v4 detection and generic fallback.
- Repository signing and package signature verification.
- No accidental selection of optimized packages on unsupported CPUs.
- Bootable fallback kernel after kernel updates.
- Upgrade and rollback test.
- Hardware compatibility matrix and release manifest.

No performance superiority claim should be made without reproducible benchmarks.
