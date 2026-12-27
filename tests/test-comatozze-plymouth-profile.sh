#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PROFILE="$TMP/profile"
mkdir -p "$PROFILE/airootfs/etc/mkinitcpio.conf.d" "$PROFILE/grub" "$PROFILE/syslinux" "$PROFILE/efiboot/loader/entries"
cat > "$PROFILE/airootfs/etc/mkinitcpio.conf.d/archiso.conf" <<'CONF'
HOOKS=(base udev microcode modconf memdisk archiso archiso_loop_mnt block filesystems keyboard)
COMPRESSION="xz"
CONF
printf 'linux /vmlinuz-linux archisobasedir=arch %%KERNEL_PARAMS%%\n' > "$PROFILE/grub/grub.cfg"
printf 'APPEND archisobasedir=arch %%KERNEL_PARAMS%%\n' > "$PROFILE/syslinux/archiso_sys-linux.cfg"
printf 'options archisobasedir=arch %%KERNEL_PARAMS%%\n' > "$PROFILE/efiboot/loader/entries/01-comatozze.conf"

bash "$ROOT/scripts/configure-comatozze-plymouth-profile.sh" "$PROFILE"
grep -q 'block plymouth filesystems' "$PROFILE/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
grep -q 'splash %KERNEL_PARAMS%' "$PROFILE/grub/grub.cfg"
grep -q 'splash %KERNEL_PARAMS%' "$PROFILE/syslinux/archiso_sys-linux.cfg"
grep -q 'splash %KERNEL_PARAMS%' "$PROFILE/efiboot/loader/entries/01-comatozze.conf"

# Running twice must not duplicate the hook or kernel parameter.
bash "$ROOT/scripts/configure-comatozze-plymouth-profile.sh" "$PROFILE"
[[ "$(grep -o 'plymouth' "$PROFILE/airootfs/etc/mkinitcpio.conf.d/archiso.conf" | wc -l)" -eq 1 ]]
[[ "$(grep -o 'splash %KERNEL_PARAMS%' "$PROFILE/grub/grub.cfg" | wc -l)" -eq 1 ]]
echo "Comatozze Plymouth profile tests passed."
