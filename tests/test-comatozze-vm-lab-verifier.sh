#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
LAB="$ROOT/scripts/comatozze-vm-lab.sh"
VERIFY="$ROOT/scripts/verify-comatozze-vm-lab.py"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT
python3 -m py_compile "$VERIFY"
mkdir -p "$TMP/mock-bin"
cat > "$TMP/mock-bin/qemu-img" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  create) shift; : > "$4" ;;
  info)
    image="${@: -1}"
    [[ -f "$image" ]] || exit 31
    printf '{"format":"qcow2","virtual-size":8589934592}\n'
    ;;
  check) [[ "$2" == -q && -f "$3" ]] || exit 32 ;;
  *) exit 33 ;;
esac
MOCK
chmod +x "$TMP/mock-bin/qemu-img"
export PATH="$TMP/mock-bin:$PATH"
bash "$LAB" --output "$TMP/lab" --disk-size 8G >/dev/null
python3 "$VERIFY" "$TMP/lab/manifest.json"
cp -a "$TMP/lab" "$TMP/corrupt"
printf 'tampered\n' >> "$TMP/corrupt/uefi-empty.info.json"
if python3 "$VERIFY" "$TMP/corrupt/manifest.json" >/dev/null 2>&1; then
  echo "Verifier accepted corrupted metadata" >&2; exit 1
fi
python3 - "$TMP/lab/manifest.json" "$TMP/traversal.json" <<'PY'
import json, pathlib, sys
data = json.loads(pathlib.Path(sys.argv[1]).read_text())
data["scenarios"][0]["image"] = "../outside.qcow2"
pathlib.Path(sys.argv[2]).write_text(json.dumps(data))
PY
if python3 "$VERIFY" "$TMP/traversal.json" >/dev/null 2>&1; then
  echo "Verifier accepted a traversal manifest" >&2; exit 1
fi
cp -a "$TMP/lab" "$TMP/symlinked"
mv "$TMP/symlinked/uefi-empty.qcow2" "$TMP/symlinked/real-image"
ln -s real-image "$TMP/symlinked/uefi-empty.qcow2"
if python3 "$VERIFY" "$TMP/symlinked/manifest.json" >/dev/null 2>&1; then
  echo "Verifier accepted a symlinked fixture" >&2; exit 1
fi
echo "Comatozze VM-lab verifier integrity and path-safety tests passed."
