#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
for command_name in uname cat free df systemctl pacman lspci comatozze-doctor; do
  cat > "$TMP/bin/$command_name" <<'STUB'
#!/usr/bin/env bash
printf 'stub:%s\n' "$(basename "$0")"
STUB
  chmod +x "$TMP/bin/$command_name"
done
python3 -m py_compile "$ROOT/lib/comatozze/support_bundle.py"
bash -n "$ROOT/bin/comatozze-support-bundle"
PATH="$TMP/bin:$PATH" bash "$ROOT/bin/comatozze-support-bundle" --help | grep -q 'Nothing is uploaded or changed'
PATH="$TMP/bin:$PATH" bash "$ROOT/bin/comatozze-support-bundle" --output "$TMP/support.zip"
python3 - "$TMP/support.zip" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as archive:
    names = set(archive.namelist())
    required = {"README.txt", "system.txt", "os-release.txt", "memory.txt",
                "storage.txt", "failed-services.txt", "packages.txt",
                "hardware.txt", "doctor.json"}
    assert required <= names, required - names
    readme = archive.read("README.txt").decode()
    assert "not uploaded" in readme
    assert "Review the contents" in readme
    assert "stub:pacman" in archive.read("packages.txt").decode()
PY
if PATH="$TMP/bin:$PATH" bash "$ROOT/bin/comatozze-support-bundle" --output "$TMP/support.zip" >/dev/null 2>&1; then
  echo "support bundle overwrote an existing archive" >&2
  exit 1
fi
echo "Comatozze support-bundle tests passed"
