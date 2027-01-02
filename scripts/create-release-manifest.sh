#!/usr/bin/env bash
set -Eeuo pipefail
[[ $# -ge 1 && $# -le 2 ]] || { echo "Usage: $0 /path/to/comatozze.iso [manifest-path]" >&2; exit 2; }
ISO="$1"
[[ -f "$ISO" && -r "$ISO" && -s "$ISO" ]] || { echo "ERROR: ISO must be an existing, readable, non-empty regular file." >&2; exit 1; }
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGES="$ROOT/iso/packages.x86_64"
OUT="${2:-$ISO.manifest.json}"
[[ ! -e "$OUT" ]] || { echo "ERROR: Refusing to overwrite existing manifest: $OUT" >&2; exit 1; }
for cmd in sha256sum python3; do command -v "$cmd" >/dev/null 2>&1 || { echo "ERROR: $cmd is required." >&2; exit 1; }; done
[[ -s "$PACKAGES" ]] || { echo "ERROR: package profile missing: $PACKAGES" >&2; exit 1; }
iso_sha="$(sha256sum -- "$ISO" | awk '{print $1}')"
packages_sha="$(sha256sum -- "$PACKAGES" | awk '{print $1}')"
source_commit="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || printf 'unknown')"
version="${COMATOZZE_VERSION:-0.1.0-dev}"
channel="${COMATOZZE_CHANNEL:-nightly}"
[[ "$version" =~ ^[0-9A-Za-z][0-9A-Za-z.+_-]*$ ]] || { echo "ERROR: invalid COMATOZZE_VERSION" >&2; exit 1; }
[[ "$channel" =~ ^(nightly|testing|stable)$ ]] || { echo "ERROR: channel must be nightly, testing, or stable" >&2; exit 1; }
mkdir -p "$(dirname -- "$OUT")"
tmp="$(mktemp "${OUT}.tmp.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
python3 - "$tmp" "$ISO" "$iso_sha" "$packages_sha" "$source_commit" "$version" "$channel" "$PACKAGES" "$(basename -- "$OUT")" <<'PY'
import json, os, pathlib, platform, sys, time
out, iso, iso_sha, packages_sha, commit, version, channel, package_file, manifest_name = sys.argv[1:]
packages = [line.strip() for line in pathlib.Path(package_file).read_text(encoding="utf-8").splitlines() if line.strip() and not line.lstrip().startswith("#")]
data = {
 "schema":"comatozze.release.v1","product":"Comatozze OS","version":version,"channel":channel,
 "architecture":platform.machine(),"source_commit":commit,
 "build_timestamp_utc":time.strftime("%Y-%m-%dT%H:%M:%SZ",time.gmtime()),
 "artifacts":[{"name":os.path.basename(iso),"size_bytes":os.path.getsize(iso),"sha256":iso_sha}],
 "package_profile":{"path":"iso/packages.x86_64","sha256":packages_sha,"packages":packages},
"signature":{"format":"minisign-detached","file":manifest_name+".minisig","required_for_distribution":True}
}
with open(out,"w",encoding="utf-8") as f: json.dump(data,f,indent=2,sort_keys=True); f.write("\n")
PY
mv -- "$tmp" "$OUT"
trap - EXIT
if [[ -n "${COMATOZZE_MINISIGN_SECRET_KEY:-}" ]]; then
 command -v minisign >/dev/null 2>&1 || { echo "ERROR: minisign is required when signing." >&2; exit 1; }
 [[ -r "$COMATOZZE_MINISIGN_SECRET_KEY" ]] || { echo "ERROR: signing key is not readable." >&2; exit 1; }
 minisign -S -s "$COMATOZZE_MINISIGN_SECRET_KEY" -m "$OUT"
 echo "Signed release metadata: $OUT.minisig"
else echo "WARNING: manifest is unsigned; suitable for local development only."; fi
printf 'Wrote Comatozze OS release manifest: %s\n' "$OUT"
