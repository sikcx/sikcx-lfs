#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ $EUID -ne 0 ]] || { echo "Run migration tests unprivileged." >&2; exit 1; }
mkdir -p "$TMP/bin" "$TMP/source-home/Documents" "$TMP/source-home/Pictures" "$TMP/source-home/.config" "$TMP/source-home/.mozilla"
mkdir -p "$TMP/source-home/.config/gtk-4.0" "$TMP/source-home/.local/bin" "$TMP/source-home/.local/share/fonts" "$TMP/source-home/.local/share/applications" "$TMP/source-home/.local/share/icons/custom" "$TMP/source-home/.local/share/themes/custom" "$TMP/source-home/.local/share/wallpapers"
cat > "$TMP/bin/pacman" <<'SH'
#!/usr/bin/env bash
case "$1" in
  -Qqe) printf 'firefox\nplasma-desktop\n' ;;
  -Qqen) printf 'firefox\nplasma-desktop\n' ;;
  -Qqem) printf 'paru\nsome-aur-app\n' ;;
  -Qq) printf 'bash\nfirefox\nplasma-desktop\nparu\n' ;;
  -Si) [[ "$2" == "firefox" || "$2" == "plasma-desktop" ]] ;;
  *) exit 2 ;;
esac
SH
chmod +x "$TMP/bin/pacman"
printf 'keep this document\n' > "$TMP/source-home/Documents/notes.txt"
printf 'do not overwrite me\n' > "$TMP/source-home/Documents/conflict.txt"
printf 'KDE preference\n' > "$TMP/source-home/.config/kdeglobals"
printf 'private app token\n' > "$TMP/source-home/.config/private-token"
printf 'browser profile secret\n' > "$TMP/source-home/.mozilla/profile.ini"
printf 'gtk settings\n' > "$TMP/source-home/.config/gtk-4.0/settings.ini"
printf 'user tool\n' > "$TMP/source-home/.local/bin/my-tool"
printf 'font asset\n' > "$TMP/source-home/.local/share/fonts/custom.ttf"
printf 'desktop launcher\n' > "$TMP/source-home/.local/share/applications/custom.desktop"
printf 'icon asset\n' > "$TMP/source-home/.local/share/icons/custom/icon.svg"
printf 'theme asset\n' > "$TMP/source-home/.local/share/themes/custom/theme.conf"
printf 'wallpaper asset\n' > "$TMP/source-home/.local/share/wallpapers/custom.jpg"
export PATH="$TMP/bin:$PATH"
HOME="$TMP/source-home" bash "$ROOT/bin/goon-migrate" backup "$TMP/backup"
HOME="$TMP/source-home" bash "$ROOT/bin/goon-migrate" backup "$TMP/backup"
[[ "$(find "$TMP/backup" -mindepth 1 -maxdepth 1 -type d -name 'goon-migration-*' | wc -l)" -eq 2 ]]
BACKUP="$(find "$TMP/backup" -mindepth 1 -maxdepth 1 -type d -name 'goon-migration-*' | sort | head -n1)"
[[ -n "$BACKUP" ]]
HOME="$TMP/source-home" bash "$ROOT/bin/goon-migrate" inspect "$BACKUP" > "$TMP/inspect.txt"
grep -q 'Checksums: valid' "$TMP/inspect.txt"
tar -tzf "$BACKUP/home-data.tar.gz" > "$TMP/archive-list.txt"
grep -q '^home/Documents/notes.txt$' "$TMP/archive-list.txt"
grep -q '^home/.config/kdeglobals
! grep -q 'private-token\|mozilla' "$TMP/archive-list.txt"
grep -q '^paru$' "$BACKUP/packages-foreign-review.txt"

mkdir -p "$TMP/target-home/Documents"
printf 'target version\n' > "$TMP/target-home/Documents/conflict.txt"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" > "$TMP/restore.txt"
STAGE="$(find "$TMP/target-home/.local/share/goon-migration" -mindepth 1 -maxdepth 1 -type d -name 'restore-*' | head -n1)"
[[ -f "$STAGE/home/Documents/notes.txt" ]]
[[ ! -f "$TMP/target-home/Documents/notes.txt" ]]

if command -v rsync >/dev/null 2>&1; then
  printf 'MERGE HOME\n' | HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" --merge > "$TMP/merge.txt"
  [[ -f "$TMP/target-home/Documents/notes.txt" ]]
  grep -q 'target version' "$TMP/target-home/Documents/conflict.txt"
fi
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" packages "$BACKUP" > "$TMP/packages.txt"
grep -q 'firefox' "$TMP/packages.txt"
! grep -q 'paru' "$TMP/packages.txt"
printf "org.mozilla.firefox\\norg.kde.Platform\\n" > "$BACKUP/flatpak-apps.txt"
(cd "$BACKUP" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
cat > "$TMP/bin/flatpak" <<'SH'
#!/usr/bin/env bash
[[ "$1" == "remotes" ]] && { printf '%s\n' flathub; exit 0; }
exit 2
SH
chmod +x "$TMP/bin/flatpak"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" flatpaks "$BACKUP" > "$TMP/flatpaks.txt"
grep -q "org.mozilla.firefox" "$TMP/flatpaks.txt"
echo "Goon OS migration backup/restore tests passed."
 "$TMP/archive-list.txt"
grep -q '^home/.config/gtk-4.0/settings.ini
! grep -q 'private-token\|mozilla' "$TMP/archive-list.txt"
grep -q '^paru$' "$BACKUP/packages-foreign-review.txt"

mkdir -p "$TMP/target-home/Documents"
printf 'target version\n' > "$TMP/target-home/Documents/conflict.txt"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" > "$TMP/restore.txt"
STAGE="$(find "$TMP/target-home/.local/share/goon-migration" -mindepth 1 -maxdepth 1 -type d -name 'restore-*' | head -n1)"
[[ -f "$STAGE/home/Documents/notes.txt" ]]
[[ ! -f "$TMP/target-home/Documents/notes.txt" ]]

if command -v rsync >/dev/null 2>&1; then
  printf 'MERGE HOME\n' | HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" --merge > "$TMP/merge.txt"
  [[ -f "$TMP/target-home/Documents/notes.txt" ]]
  grep -q 'target version' "$TMP/target-home/Documents/conflict.txt"
fi
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" packages "$BACKUP" > "$TMP/packages.txt"
grep -q 'firefox' "$TMP/packages.txt"
! grep -q 'paru' "$TMP/packages.txt"
printf "org.mozilla.firefox\\norg.kde.Platform\\n" > "$BACKUP/flatpak-apps.txt"
(cd "$BACKUP" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
cat > "$TMP/bin/flatpak" <<'SH'
#!/usr/bin/env bash
[[ "$1" == "remotes" ]] && { printf '%s\n' flathub; exit 0; }
exit 2
SH
chmod +x "$TMP/bin/flatpak"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" flatpaks "$BACKUP" > "$TMP/flatpaks.txt"
grep -q "org.mozilla.firefox" "$TMP/flatpaks.txt"
echo "Goon OS migration backup/restore tests passed."
 "$TMP/archive-list.txt"
grep -q '^home/.local/bin/my-tool
! grep -q 'private-token\|mozilla' "$TMP/archive-list.txt"
grep -q '^paru$' "$BACKUP/packages-foreign-review.txt"

mkdir -p "$TMP/target-home/Documents"
printf 'target version\n' > "$TMP/target-home/Documents/conflict.txt"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" > "$TMP/restore.txt"
STAGE="$(find "$TMP/target-home/.local/share/goon-migration" -mindepth 1 -maxdepth 1 -type d -name 'restore-*' | head -n1)"
[[ -f "$STAGE/home/Documents/notes.txt" ]]
[[ ! -f "$TMP/target-home/Documents/notes.txt" ]]

if command -v rsync >/dev/null 2>&1; then
  printf 'MERGE HOME\n' | HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" --merge > "$TMP/merge.txt"
  [[ -f "$TMP/target-home/Documents/notes.txt" ]]
  grep -q 'target version' "$TMP/target-home/Documents/conflict.txt"
fi
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" packages "$BACKUP" > "$TMP/packages.txt"
grep -q 'firefox' "$TMP/packages.txt"
! grep -q 'paru' "$TMP/packages.txt"
printf "org.mozilla.firefox\\norg.kde.Platform\\n" > "$BACKUP/flatpak-apps.txt"
(cd "$BACKUP" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
cat > "$TMP/bin/flatpak" <<'SH'
#!/usr/bin/env bash
[[ "$1" == "remotes" ]] && { printf '%s\n' flathub; exit 0; }
exit 2
SH
chmod +x "$TMP/bin/flatpak"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" flatpaks "$BACKUP" > "$TMP/flatpaks.txt"
grep -q "org.mozilla.firefox" "$TMP/flatpaks.txt"
echo "Goon OS migration backup/restore tests passed."
 "$TMP/archive-list.txt"
grep -q '^home/.local/share/fonts/custom.ttf
! grep -q 'private-token\|mozilla' "$TMP/archive-list.txt"
grep -q '^paru$' "$BACKUP/packages-foreign-review.txt"

mkdir -p "$TMP/target-home/Documents"
printf 'target version\n' > "$TMP/target-home/Documents/conflict.txt"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" > "$TMP/restore.txt"
STAGE="$(find "$TMP/target-home/.local/share/goon-migration" -mindepth 1 -maxdepth 1 -type d -name 'restore-*' | head -n1)"
[[ -f "$STAGE/home/Documents/notes.txt" ]]
[[ ! -f "$TMP/target-home/Documents/notes.txt" ]]

if command -v rsync >/dev/null 2>&1; then
  printf 'MERGE HOME\n' | HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" --merge > "$TMP/merge.txt"
  [[ -f "$TMP/target-home/Documents/notes.txt" ]]
  grep -q 'target version' "$TMP/target-home/Documents/conflict.txt"
fi
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" packages "$BACKUP" > "$TMP/packages.txt"
grep -q 'firefox' "$TMP/packages.txt"
! grep -q 'paru' "$TMP/packages.txt"
printf "org.mozilla.firefox\\norg.kde.Platform\\n" > "$BACKUP/flatpak-apps.txt"
(cd "$BACKUP" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
cat > "$TMP/bin/flatpak" <<'SH'
#!/usr/bin/env bash
[[ "$1" == "remotes" ]] && { printf '%s\n' flathub; exit 0; }
exit 2
SH
chmod +x "$TMP/bin/flatpak"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" flatpaks "$BACKUP" > "$TMP/flatpaks.txt"
grep -q "org.mozilla.firefox" "$TMP/flatpaks.txt"
echo "Goon OS migration backup/restore tests passed."
 "$TMP/archive-list.txt"
grep -q '^home/.local/share/applications/custom.desktop
! grep -q 'private-token\|mozilla' "$TMP/archive-list.txt"
grep -q '^paru$' "$BACKUP/packages-foreign-review.txt"

mkdir -p "$TMP/target-home/Documents"
printf 'target version\n' > "$TMP/target-home/Documents/conflict.txt"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" > "$TMP/restore.txt"
STAGE="$(find "$TMP/target-home/.local/share/goon-migration" -mindepth 1 -maxdepth 1 -type d -name 'restore-*' | head -n1)"
[[ -f "$STAGE/home/Documents/notes.txt" ]]
[[ ! -f "$TMP/target-home/Documents/notes.txt" ]]

if command -v rsync >/dev/null 2>&1; then
  printf 'MERGE HOME\n' | HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" --merge > "$TMP/merge.txt"
  [[ -f "$TMP/target-home/Documents/notes.txt" ]]
  grep -q 'target version' "$TMP/target-home/Documents/conflict.txt"
fi
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" packages "$BACKUP" > "$TMP/packages.txt"
grep -q 'firefox' "$TMP/packages.txt"
! grep -q 'paru' "$TMP/packages.txt"
printf "org.mozilla.firefox\\norg.kde.Platform\\n" > "$BACKUP/flatpak-apps.txt"
(cd "$BACKUP" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
cat > "$TMP/bin/flatpak" <<'SH'
#!/usr/bin/env bash
[[ "$1" == "remotes" ]] && { printf '%s\n' flathub; exit 0; }
exit 2
SH
chmod +x "$TMP/bin/flatpak"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" flatpaks "$BACKUP" > "$TMP/flatpaks.txt"
grep -q "org.mozilla.firefox" "$TMP/flatpaks.txt"
echo "Goon OS migration backup/restore tests passed."
 "$TMP/archive-list.txt"
grep -q '^home/.local/share/icons/custom/icon.svg
! grep -q 'private-token\|mozilla' "$TMP/archive-list.txt"
grep -q '^paru$' "$BACKUP/packages-foreign-review.txt"

mkdir -p "$TMP/target-home/Documents"
printf 'target version\n' > "$TMP/target-home/Documents/conflict.txt"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" > "$TMP/restore.txt"
STAGE="$(find "$TMP/target-home/.local/share/goon-migration" -mindepth 1 -maxdepth 1 -type d -name 'restore-*' | head -n1)"
[[ -f "$STAGE/home/Documents/notes.txt" ]]
[[ ! -f "$TMP/target-home/Documents/notes.txt" ]]

if command -v rsync >/dev/null 2>&1; then
  printf 'MERGE HOME\n' | HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" --merge > "$TMP/merge.txt"
  [[ -f "$TMP/target-home/Documents/notes.txt" ]]
  grep -q 'target version' "$TMP/target-home/Documents/conflict.txt"
fi
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" packages "$BACKUP" > "$TMP/packages.txt"
grep -q 'firefox' "$TMP/packages.txt"
! grep -q 'paru' "$TMP/packages.txt"
printf "org.mozilla.firefox\\norg.kde.Platform\\n" > "$BACKUP/flatpak-apps.txt"
(cd "$BACKUP" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
cat > "$TMP/bin/flatpak" <<'SH'
#!/usr/bin/env bash
[[ "$1" == "remotes" ]] && { printf '%s\n' flathub; exit 0; }
exit 2
SH
chmod +x "$TMP/bin/flatpak"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" flatpaks "$BACKUP" > "$TMP/flatpaks.txt"
grep -q "org.mozilla.firefox" "$TMP/flatpaks.txt"
echo "Goon OS migration backup/restore tests passed."
 "$TMP/archive-list.txt"
grep -q '^home/.local/share/themes/custom/theme.conf
! grep -q 'private-token\|mozilla' "$TMP/archive-list.txt"
grep -q '^paru$' "$BACKUP/packages-foreign-review.txt"

mkdir -p "$TMP/target-home/Documents"
printf 'target version\n' > "$TMP/target-home/Documents/conflict.txt"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" > "$TMP/restore.txt"
STAGE="$(find "$TMP/target-home/.local/share/goon-migration" -mindepth 1 -maxdepth 1 -type d -name 'restore-*' | head -n1)"
[[ -f "$STAGE/home/Documents/notes.txt" ]]
[[ ! -f "$TMP/target-home/Documents/notes.txt" ]]

if command -v rsync >/dev/null 2>&1; then
  printf 'MERGE HOME\n' | HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" --merge > "$TMP/merge.txt"
  [[ -f "$TMP/target-home/Documents/notes.txt" ]]
  grep -q 'target version' "$TMP/target-home/Documents/conflict.txt"
fi
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" packages "$BACKUP" > "$TMP/packages.txt"
grep -q 'firefox' "$TMP/packages.txt"
! grep -q 'paru' "$TMP/packages.txt"
printf "org.mozilla.firefox\\norg.kde.Platform\\n" > "$BACKUP/flatpak-apps.txt"
(cd "$BACKUP" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
cat > "$TMP/bin/flatpak" <<'SH'
#!/usr/bin/env bash
[[ "$1" == "remotes" ]] && { printf '%s\n' flathub; exit 0; }
exit 2
SH
chmod +x "$TMP/bin/flatpak"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" flatpaks "$BACKUP" > "$TMP/flatpaks.txt"
grep -q "org.mozilla.firefox" "$TMP/flatpaks.txt"
echo "Goon OS migration backup/restore tests passed."
 "$TMP/archive-list.txt"
grep -q '^home/.local/share/wallpapers/custom.jpg
! grep -q 'private-token\|mozilla' "$TMP/archive-list.txt"
grep -q '^paru$' "$BACKUP/packages-foreign-review.txt"

mkdir -p "$TMP/target-home/Documents"
printf 'target version\n' > "$TMP/target-home/Documents/conflict.txt"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" > "$TMP/restore.txt"
STAGE="$(find "$TMP/target-home/.local/share/goon-migration" -mindepth 1 -maxdepth 1 -type d -name 'restore-*' | head -n1)"
[[ -f "$STAGE/home/Documents/notes.txt" ]]
[[ ! -f "$TMP/target-home/Documents/notes.txt" ]]

if command -v rsync >/dev/null 2>&1; then
  printf 'MERGE HOME\n' | HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" --merge > "$TMP/merge.txt"
  [[ -f "$TMP/target-home/Documents/notes.txt" ]]
  grep -q 'target version' "$TMP/target-home/Documents/conflict.txt"
fi
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" packages "$BACKUP" > "$TMP/packages.txt"
grep -q 'firefox' "$TMP/packages.txt"
! grep -q 'paru' "$TMP/packages.txt"
printf "org.mozilla.firefox\\norg.kde.Platform\\n" > "$BACKUP/flatpak-apps.txt"
(cd "$BACKUP" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
cat > "$TMP/bin/flatpak" <<'SH'
#!/usr/bin/env bash
[[ "$1" == "remotes" ]] && { printf '%s\n' flathub; exit 0; }
exit 2
SH
chmod +x "$TMP/bin/flatpak"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" flatpaks "$BACKUP" > "$TMP/flatpaks.txt"
grep -q "org.mozilla.firefox" "$TMP/flatpaks.txt"
echo "Goon OS migration backup/restore tests passed."
 "$TMP/archive-list.txt"
! grep -q 'private-token\|mozilla' "$TMP/archive-list.txt"
grep -q '^paru$' "$BACKUP/packages-foreign-review.txt"

mkdir -p "$TMP/target-home/Documents"
printf 'target version\n' > "$TMP/target-home/Documents/conflict.txt"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" > "$TMP/restore.txt"
STAGE="$(find "$TMP/target-home/.local/share/goon-migration" -mindepth 1 -maxdepth 1 -type d -name 'restore-*' | head -n1)"
[[ -f "$STAGE/home/Documents/notes.txt" ]]
[[ ! -f "$TMP/target-home/Documents/notes.txt" ]]

if command -v rsync >/dev/null 2>&1; then
  printf 'MERGE HOME\n' | HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" restore "$BACKUP" --merge > "$TMP/merge.txt"
  [[ -f "$TMP/target-home/Documents/notes.txt" ]]
  grep -q 'target version' "$TMP/target-home/Documents/conflict.txt"
fi
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" packages "$BACKUP" > "$TMP/packages.txt"
grep -q 'firefox' "$TMP/packages.txt"
! grep -q 'paru' "$TMP/packages.txt"
printf "org.mozilla.firefox\\norg.kde.Platform\\n" > "$BACKUP/flatpak-apps.txt"
(cd "$BACKUP" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
cat > "$TMP/bin/flatpak" <<'SH'
#!/usr/bin/env bash
[[ "$1" == "remotes" ]] && { printf '%s\n' flathub; exit 0; }
exit 2
SH
chmod +x "$TMP/bin/flatpak"
HOME="$TMP/target-home" bash "$ROOT/bin/goon-migrate" flatpaks "$BACKUP" > "$TMP/flatpaks.txt"
grep -q "org.mozilla.firefox" "$TMP/flatpaks.txt"
echo "Goon OS migration backup/restore tests passed."
