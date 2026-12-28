#!/usr/bin/env bash
set -Eeuo pipefail

PROFILE="\${1:-}"
[[ -n "$PROFILE" && -d "$PROFILE" ]] || {
  echo "Usage: bash configure-comatozze-plymouth-profile.sh PROFILE_DIRECTORY" >&2
  exit 2
}

# Plymouth must be present in the initramfs, not merely installed in the
# live root filesystem. Keep Archiso's live-root hooks intact and insert
# Plymouth after the init hook (systemd or udev) as required by mkinitcpio.
mkinitcpio_conf="$PROFILE/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
[[ -f "$mkinitcpio_conf" ]] || {
  echo "ERROR: Archiso mkinitcpio drop-in not found: $mkinitcpio_conf" >&2
  exit 1
}

python - "$mkinitcpio_conf" <<'PY'
import re
import sys
from pathlib import Path

path = Path(sys.argv[1])
text = path.read_text()
match = re.search(r"(?m)^HOOKS=(\([^\n]*\))\s*$", text)
if not match:
    raise SystemExit("ERROR: Could not find a single-line HOOKS array in Archiso mkinitcpio config.")
hooks = re.findall(r"[^\s()]+", match.group(1))
hooks = [hook for hook in hooks if hook not in {"plymouth", "archiso_pxe_common", "archiso_pxe_nbd", "archiso_pxe_http", "archiso_pxe_nfs"}]
if "systemd" in hooks:
    index = hooks.index("systemd") + 1
elif "udev" in hooks:
    index = hooks.index("udev") + 1
elif "base" in hooks:
    index = hooks.index("base") + 1
else:
    raise SystemExit("ERROR: No systemd, udev, or base init hook found; refusing to guess Plymouth hook order.")
hooks.insert(index, "plymouth")
replacement = "HOOKS=(" + " ".join(hooks) + ")"
text = text[:match.start()] + replacement + text[match.end():]
path.write_text(text)
PY

grep -q '^HOOKS=.*plymouth' "$mkinitcpio_conf" || {
  echo "ERROR: Plymouth hook was not enabled in the Archiso initramfs." >&2
  exit 1
}
grep -q '^HOOKS=.*archiso_loop_mnt.*block filesystems' "$mkinitcpio_conf" || {
  echo "ERROR: expected stock Archiso live-root hooks are missing or out of order." >&2
  exit 1
}

mapfile -t boot_configs < <(find "$PROFILE" -type f \
  \( -path '*/grub/*.cfg' -o -path '*/syslinux/*.cfg' -o -path '*/efiboot/loader/entries/*.conf' \) -print | sort)
(( \${#boot_configs[@]} > 0 )) || {
  echo "ERROR: no supported Archiso boot configuration templates found." >&2
  exit 1
}

for config in "\${boot_configs[@]}"; do
  # Keep serial diagnostics while enabling the graphical Plymouth splash.
  sed -E -i '/^[[:space:]]*(APPEND|options|linux|linuxefi)[[:space:]]/ {
    /(^|[[:space:]])splash([[:space:]]|$)/! s/$/ splash/
  }' "$config"
done

printf 'Enabled Plymouth in the Archiso initramfs and added splash to %d boot templates.\n' "\${#boot_configs[@]}"
