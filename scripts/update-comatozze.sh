#!/usr/bin/env bash
set -Eeuo pipefail

REPOSITORY="https://github.com/sikcx/sikcx-lfs.git"
BRANCH="cachyos-inspired"
VERSION_FILE="/usr/share/comatozze/version"
LIB_DIR="/usr/local/lib/comatozze"

die() { printf 'Comatozze updater: ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'EOF'
Usage:
  comatozze self-update --check
  comatozze self-update --apply

Checks or installs Comatozze OS tools, desktop integration, and artwork
from the cachyos-inspired GitHub branch. This does not upgrade Arch packages.
EOF
}
mode="${1:---check}"
[[ $# -le 1 ]] || { usage >&2; exit 2; }
case "$mode" in --help|-h) usage; exit 0 ;; --check|--apply) ;; *) usage >&2; exit 2 ;; esac

for tool in git sudo; do
  command -v "$tool" >/dev/null 2>&1 || die "Required command is missing: $tool"
done
[[ $EUID -ne 0 ]] || die "Run as your normal user, not through a root shell."
command -v pacman >/dev/null 2>&1 || die "This updater requires an Arch-based Comatozze installation."

tmp="$(mktemp -d "${TMPDIR:-/tmp}/comatozze-update.XXXXXXXX")"
trap 'rm -rf -- "$tmp"' EXIT
source_dir="$tmp/source"

printf 'Checking Comatozze OS updates from %s (%s)...\n' "$REPOSITORY" "$BRANCH"
if ! git -c advice.detachedHead=false clone --quiet --depth 1 --single-branch --branch "$BRANCH" "$REPOSITORY" "$source_dir"; then
  die "Could not fetch GitHub. Check your connection and GitHub access. This repository is private, so Git must already be authenticated."
fi
new_version="$(git -C "$source_dir" rev-parse HEAD)"
[[ "$new_version" =~ ^[0-9a-f]{40}$ ]] || die "GitHub returned an invalid commit ID."
for required in "$source_dir/bin/comatozze" "$source_dir/bin/comatozze-doctor" "$source_dir/customize/comatozze.css" "$source_dir/scripts/configure-cachyos-repos.sh" "$source_dir/scripts/install-comatozze-artwork.sh" "$source_dir/images/wallpaper.png" "$source_dir/images/lockscreen.png" "$source_dir/images/bootscreen.png"; do
  [[ -s "$required" ]] || die "Update is incomplete; missing $required"
done
old_version="not recorded"
[[ -r "$VERSION_FILE" ]] && old_version="$(<"$VERSION_FILE")"
printf 'Installed version: %s\nAvailable version: %s\n' "$old_version" "$new_version"
if [[ "$old_version" == "$new_version" ]]; then
  echo "Comatozze OS is already up to date."
  exit 0
fi
if [[ "$mode" == "--check" ]]; then
  echo "Update available. Run: comatozze self-update --apply"
  exit 0
fi

echo
echo "This will replace Comatozze-managed command-line tools, desktop entries,"
echo "the GTK theme file, and Comatozze wallpaper/lockscreen/boot artwork."
echo "It will not run pacman, change bootloader settings, or touch your home files."
read -r -p "Type COMATOZZE-SELF-UPDATE to continue: " answer
[[ "$answer" == "COMATOZZE-SELF-UPDATE" ]] || die "Cancelled."

sudo -v
sudo install -d /usr/local/bin "$LIB_DIR" /usr/share/gtk-4.0 /usr/share/applications /usr/share/comatozze
shopt -s nullglob
binaries=("$source_dir"/bin/*)
(("${#binaries[@]}" > 0)) || die "No command-line tools were found in the update."
for file in "${binaries[@]}"; do
  [[ -f "$file" ]] || continue
  sudo install -m 0755 "$file" "/usr/local/bin/${file##*/}"
done

for pair in "comatozze-pkg:goon-pkg" "comatozze-deb:goon-deb" "comatozze-center:goon-center" "comatozze-cachyos:goon-cachyos" "comatozze-install:goon-install" "comatozze-migrate:goon-migrate" "comatozze-cpu-tier:goon-detect-cpu-tier"; do
  name="${pair%%:*}"; target="${pair#*:}"
  [[ -x "/usr/local/bin/$target" ]] && sudo ln -sfn "$target" "/usr/local/bin/$name"
done

sudo install -m 0644 "$source_dir/customize/comatozze.css" /usr/share/gtk-4.0/comatozze.css
desktop_files=("$source_dir"/customize/*.desktop)
for file in "${desktop_files[@]}"; do
  [[ -f "$file" ]] && sudo install -m 0644 "$file" "/usr/share/applications/${file##*/}"
done
sudo install -m 0755 "$source_dir/scripts/configure-cachyos-repos.sh" "$LIB_DIR/configure-cachyos-repos.sh"
sudo install -m 0755 "$source_dir/scripts/install-comatozze-artwork.sh" "$LIB_DIR/install-comatozze-artwork.sh"
sudo install -m 0755 "$source_dir/scripts/update-comatozze.sh" "$LIB_DIR/update-comatozze.sh"
sudo bash "$source_dir/scripts/install-comatozze-artwork.sh"
printf '%s\n' "$new_version" | sudo tee "$VERSION_FILE" >/dev/null
echo "Comatozze OS updated successfully to $new_version."
echo "New kernel or boot splash activation is not performed automatically."
