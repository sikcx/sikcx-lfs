#!/usr/bin/env bash
set -Eeuo pipefail

PROFILE="${1:-}"
[[ -n "$PROFILE" && -d "$PROFILE" ]] || {
  echo "Usage: bash configure-comatozze-plymouth-profile.sh PROFILE_DIRECTORY" >&2
  exit 2
}

# Keep the local ISO initramfs minimal and reliable. Plymouth and PXE hooks
# are not needed for optical/USB live boot; PXE hooks require optional NFS/NBD
# helper binaries and otherwise make mkinitcpio report an incomplete image.
# Branding remains in the desktop/theme.
mkinitcpio_conf="$PROFILE/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
[[ -f "$mkinitcpio_conf" ]] || {
  echo "ERROR: Archiso mkinitcpio drop-in not found: $mkinitcpio_conf" >&2
  exit 1
}
if grep -q '^HOOKS=' "$mkinitcpio_conf"; then
  sed -E -i '/^HOOKS=/ {
    s/[[:space:]]+plymouth([[:space:]]|\))/\1/g
    s/[[:space:]]+archiso_pxe_(common|nbd|http|nfs)([[:space:]]|\))/\2/g
    s/[[:space:]]+/ /g
  }' "$mkinitcpio_conf"
fi
grep -q '^HOOKS=.*archiso_loop_mnt.*block filesystems' "$mkinitcpio_conf" || {
  echo "ERROR: expected stock Archiso live-root hooks are missing or out of order." >&2
  exit 1
}
if grep -q '^HOOKS=.*plymouth' "$mkinitcpio_conf"; then
  echo "ERROR: Plymouth must not be injected into the live initramfs." >&2
  exit 1
fi

mapfile -t boot_configs < <(find "$PROFILE" -type f \
  \( -path '*/grub/*.cfg' -o -path '*/syslinux/*.cfg' -o -path '*/efiboot/loader/entries/*.conf' \) -print | sort)
(( ${#boot_configs[@]} > 0 )) || {
  echo "ERROR: no supported Archiso boot configuration templates found." >&2
  exit 1
}

for config in "${boot_configs[@]}"; do
  # Do not add a splash argument to the live kernel command line.
  sed -i 's/[[:space:]]splash\([[:space:]]\|$\)/\1/g' "$config"
done

printf 'Configured minimal local-ISO initramfs hooks and disabled Plymouth splash in %d boot templates.\n' "${#boot_configs[@]}"
