#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PROFILE="$TMP/profile"
mkdir -p "$PROFILE/airootfs/etc/mkinitcpio.conf.d" "$PROFILE/grub" "$PROFILE/syslinux" "$PROFILE/efiboot/loader/entries"
cat > "$PROFILE/airootfs/etc/mkinitcpio.conf.d/archiso.conf" <<'CONF'
HOOKS=(base udev microcode modconf memdisk archiso archiso_loop_mnt archiso_pxe_common archiso_pxe_nbd archiso_pxe_http archiso_pxe_nfs block plymouth filesystems keyboard)
COMPRESSION="xz"
CONF
printf 'linux /vmlinuz-linux archisobasedir=arch splash %%KERNEL_PARAMS%%\n' > "$PROFILE/grub/grub.cfg"
printf 'APPEND archisobasedir=arch splash %%KERNEL_PARAMS%%\n' > "$PROFILE/syslinux/archiso_sys-linux.cfg"
printf 'options archisobasedir=arch splash %%KERNEL_PARAMS%%\n' > "$PROFILE/efiboot/loader/entries/01-comatozze.conf"

bash "$ROOT/scripts/configure-comatozze-plymouth-profile.sh" "$PROFILE"
grep -q 'archiso_loop_mnt block filesystems' "$PROFILE/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
! grep -q '^HOOKS=.*plymouth' "$PROFILE/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
! grep -q 'archiso_pxe_' "$PROFILE/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
! grep -q 'splash' "$PROFILE/grub/grub.cfg"
! grep -q 'splash' "$PROFILE/syslinux/archiso_sys-linux.cfg"
! grep -q 'splash' "$PROFILE/efiboot/loader/entries/01-comatozze.conf"

# Running twice must not change the known-good hook order or add splash args.
bash "$ROOT/scripts/configure-comatozze-plymouth-profile.sh" "$PROFILE"
grep -q 'archiso_loop_mnt block filesystems' "$PROFILE/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
! grep -q 'splash' "$PROFILE/grub/grub.cfg"
echo "Comatozze Archiso boot-profile tests passed."
