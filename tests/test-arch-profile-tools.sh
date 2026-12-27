#!/usr/bin/env bash
set -Eeuo pipefail
set -x
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if [[ $EUID -eq 0 ]]; then
  echo "Run tests as an unprivileged user." >&2
  exit 1
fi

mkdir -p "$TMP/bin" "$TMP/profile/airootfs"
cat > "$TMP/bin/pacman" <<'PACMAN'
#!/usr/bin/env bash
[[ "$1" == "-Si" && "$2" == "present" ]]
PACMAN
chmod +x "$TMP/bin/pacman"
printf 'present\n' > "$TMP/present.list"
PATH="$TMP/bin:$PATH" bash "$ROOT/scripts/check-package-resolution.sh" "$TMP/present.list" > "$TMP/package-ok.log"
grep -q 'All listed names resolve' "$TMP/package-ok.log"

printf 'present\nmissing\n' > "$TMP/missing.list"
if PATH="$TMP/bin:$PATH" bash "$ROOT/scripts/check-package-resolution.sh" "$TMP/missing.list" > "$TMP/package-missing.log" 2>&1; then
  echo "Package resolver test failed to reject an unavailable package." >&2
  exit 1
fi
grep -q 'MISSING missing' "$TMP/package-missing.log"

cp "$ROOT/iso/packages.x86_64" "$TMP/profile/packages.x86_64"
printf '#!/usr/bin/env bash\n' > "$TMP/profile/profiledef.sh"
printf '[options]\n' > "$TMP/profile/pacman.conf"
bash "$ROOT/scripts/audit-archiso-profile.sh" "$TMP/profile" > "$TMP/profile-ok.log"
grep -q 'passed' "$TMP/profile-ok.log"

printf 'tampered-package\n' >> "$TMP/profile/packages.x86_64"
if bash "$ROOT/scripts/audit-archiso-profile.sh" "$TMP/profile" > "$TMP/profile-bad.log" 2>&1; then
  echo "Profile audit test failed to detect a changed package list." >&2
  exit 1
fi
grep -q 'package list differs' "$TMP/profile-bad.log"

echo "Arch edition helper tests passed."
