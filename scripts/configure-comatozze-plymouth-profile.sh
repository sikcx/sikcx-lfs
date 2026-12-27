#!/usr/bin/env bash
set -Eeuo pipefail

PROFILE="${1:-}"
[[ -n "$PROFILE" && -d "$PROFILE" ]] || {
  echo "Usage: bash configure-comatozze-plymouth-profile.sh PROFILE_DIRECTORY" >&2
  exit 2
}

mkinitcpio_conf="$PROFILE/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
[[ -f "$mkinitcpio_conf" ]] || {
  echo "ERROR: Archiso mkinitcpio drop-in not found: $mkinitcpio_conf" >&2
  exit 1
}

if ! grep -Eq '^HOOKS=.*(^|[[:space:]])plymouth([[:space:]]|\))' "$mkinitcpio_conf"; then
  grep -q '^HOOKS=.* block filesystems' "$mkinitcpio_conf" || {
    echo "ERROR: cannot safely place Plymouth before block/filesystems hooks." >&2
    exit 1
  }
  sed -i 's/ block filesystems/ plymouth block filesystems/' "$mkinitcpio_conf"
fi
grep -Eq '^HOOKS=.* plymouth block filesystems' "$mkinitcpio_conf" || {
  echo "ERROR: Plymouth hook is not in the expected initramfs position." >&2
  exit 1
}

mapfile -t boot_configs < <(find "$PROFILE" -type f \
  \( -path '*/grub/*.cfg' -o -path '*/syslinux/*.cfg' -o -path '*/efiboot/loader/entries/*.conf' \) -print | sort)
(( ${#boot_configs[@]} > 0 )) || {
  echo "ERROR: no supported Archiso boot configuration templates found." >&2
  exit 1
}

patched=0
for config in "${boot_configs[@]}"; do
  if grep -q '%KERNEL_PARAMS%' "$config"; then
    if ! grep -q 'splash %KERNEL_PARAMS%' "$config"; then
      sed -i 's/%KERNEL_PARAMS%/splash %KERNEL_PARAMS%/g' "$config"
    fi
    patched=$((patched + 1))
  fi
done
(( patched > 0 )) || {
  echo "ERROR: no kernel parameter placeholders found in boot templates." >&2
  exit 1
}

printf 'Configured Plymouth initramfs hook and splash kernel parameter in %d boot templates.\n' "$patched"
