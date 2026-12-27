#!/usr/bin/env bash
set -Eeuo pipefail
usage(){ echo "Usage: $0 MANIFEST.json [--public-key KEY] [--allow-unsigned]"; }
[[ $# -ge 1 ]] || { usage >&2; exit 2; }
MANIFEST="$1"; shift
PUBKEY=""${COMATOZZE_RELEASE_PUBLIC_KEY:-/usr/share/comatozze/release.pub}""
ALLOW_UNSIGNED=0
while (($#)); do
  case "$1" in
    --public-key) (($# >= 2)) || { usage >&2; exit 2; }; PUBKEY="$2"; shift 2 ;;
    --allow-unsigned) ALLOW_UNSIGNED=1; shift ;;
    *) usage >&2; exit 2 ;;
  esac
done
[[ -f "$MANIFEST" && ! -L "$MANIFEST" && -s "$MANIFEST" ]] || { echo "ERROR: manifest must be a non-symlink regular file." >&2; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "ERROR: python3 is required." >&2; exit 1; }
ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
python3 - "$MANIFEST" "$ROOT" <<'PY'
import hashlib, json, pathlib, re, sys
manifest = pathlib.Path(sys.argv[1]).resolve()
root = pathlib.Path(sys.argv[2]).resolve()
def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("duplicate JSON key: " + key)
        result[key] = value
    return result
try:
    with manifest.open(encoding="utf-8") as stream:
        data = json.load(stream, object_pairs_hook=unique_object)
except Exception as exc:
    raise SystemExit(f"ERROR: invalid JSON manifest: {exc}")
if not isinstance(data, dict):
    raise SystemExit("ERROR: manifest root must be an object")
required = ("schema", "product", "version", "channel", "architecture",
            "source_commit", "artifacts", "package_profile", "signature")
missing = [key for key in required if key not in data]
if missing:
    raise SystemExit("ERROR: missing fields: " + ", ".join(missing))
if data["schema"] != "comatozze.release.v1" or data["product"] != "Comatozze OS":
    raise SystemExit("ERROR: unsupported release manifest identity/schema")
if data["channel"] not in ("nightly", "testing", "stable"):
    raise SystemExit("ERROR: invalid release channel")
if not isinstance(data["version"], str) or not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.+_-]*", data["version"]):
    raise SystemExit("ERROR: invalid release version")
if not isinstance(data["architecture"], str) or not re.fullmatch(r"[A-Za-z0-9_-]+", data["architecture"]):
    raise SystemExit("ERROR: invalid architecture")
commit = data["source_commit"]
if not isinstance(commit, str) or not (commit == "unknown" or re.fullmatch(r"[0-9a-f]{40}", commit)):
    raise SystemExit("ERROR: invalid source commit")
if data["channel"] == "stable" and commit == "unknown":
    raise SystemExit("ERROR: stable releases require a known source commit")
artifacts = data["artifacts"]
if not isinstance(artifacts, list) or not artifacts or len(artifacts) > 100:
    raise SystemExit("ERROR: manifest must contain between 1 and 100 artifacts")
seen = set()
for artifact in artifacts:
    if not isinstance(artifact, dict):
        raise SystemExit("ERROR: invalid artifact entry")
    name = artifact.get("name")
    if not isinstance(name, str) or name in ("", ".", "..") or pathlib.PurePath(name).name != name or "/" in name or "\\" in name:
        raise SystemExit("ERROR: unsafe artifact filename")
    if name in seen:
        raise SystemExit("ERROR: duplicate artifact filename")
    seen.add(name)
    digest = artifact.get("sha256")
    if not isinstance(digest, str) or not re.fullmatch(r"[0-9a-f]{64}", digest):
        raise SystemExit("ERROR: invalid artifact SHA-256")
    size = artifact.get("size_bytes")
    if type(size) is not int or size <= 0:
        raise SystemExit("ERROR: invalid artifact size")
    artifact_path = manifest.parent / name
    if artifact_path.is_symlink() or not artifact_path.is_file():
        raise SystemExit(f"ERROR: artifact missing or symlinked: {name}")
    if artifact_path.stat().st_size != size:
        raise SystemExit(f"ERROR: artifact size mismatch: {name}")
    hasher = hashlib.sha256()
    with artifact_path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            hasher.update(chunk)
    if hasher.hexdigest() != digest:
        raise SystemExit(f"ERROR: artifact digest mismatch: {name}")
    print(f"Artifact verified: {name}")
profile = data["package_profile"]
if not isinstance(profile, dict):
    raise SystemExit("ERROR: invalid package profile metadata")
relative = profile.get("path")
if not isinstance(relative, str) or not relative or "\\" in relative:
    raise SystemExit("ERROR: invalid package profile path")
relpath = pathlib.PurePosixPath(relative)
if relpath.is_absolute() or any(part in ("", ".", "..") for part in relpath.parts):
    raise SystemExit("ERROR: invalid package profile path")
profile_path = root.joinpath(*relpath.parts)
if profile_path.is_symlink() or not profile_path.is_file():
    raise SystemExit("ERROR: package profile missing or symlinked")
try:
    profile_path.resolve(strict=True).relative_to(root)
except (OSError, ValueError):
    raise SystemExit("ERROR: package profile escapes the source tree")
profile_digest = profile.get("sha256")
if not isinstance(profile_digest, str) or not re.fullmatch(r"[0-9a-f]{64}", profile_digest):
    raise SystemExit("ERROR: invalid package profile SHA-256")
if hashlib.sha256(profile_path.read_bytes()).hexdigest() != profile_digest:
    raise SystemExit("ERROR: package profile digest mismatch")
packages = profile.get("packages")
if not isinstance(packages, list) or not all(
    isinstance(item, str) and re.fullmatch(r"[A-Za-z0-9@._+-]+", item) for item in packages
):
    raise SystemExit("ERROR: invalid package profile list")
if len(packages) != len(set(packages)):
    raise SystemExit("ERROR: duplicate package in profile list")
actual_packages = [
    line.strip() for line in profile_path.read_text(encoding="utf-8").splitlines()
    if line.strip() and not line.lstrip().startswith("#")
]
if packages != actual_packages:
    raise SystemExit("ERROR: package list does not match the referenced profile")
signature = data["signature"]
if not isinstance(signature, dict) or signature.get("format") != "minisign-detached":
    raise SystemExit("ERROR: invalid signature metadata")
if signature.get("file") != manifest.name + ".minisig" or signature.get("required_for_distribution") is not True:
    raise SystemExit("ERROR: signature metadata does not match detached signature convention")
print(f"Manifest structure and payloads OK: Comatozze OS {data['version']} ({data['channel']})")
PY
sig="$MANIFEST.minisig"
if [[ -s "$sig" ]]; then
  [[ ! -L "$sig" ]] || { echo "ERROR: refusing symlinked signature file." >&2; exit 1; }
  command -v minisign >/dev/null 2>&1 || { echo "ERROR: minisign is required to verify signed metadata." >&2; exit 1; }
  [[ -r "$PUBKEY" && ! -L "$PUBKEY" ]] || { echo "ERROR: trusted public key not found or symlinked: $PUBKEY" >&2; exit 1; }
  minisign -V -m "$MANIFEST" -x "$sig" -p "$PUBKEY"
elif (( ALLOW_UNSIGNED )); then
  echo "WARNING: accepting unsigned development metadata by explicit request."
else
  echo "ERROR: release manifest has no detached signature. Use --allow-unsigned only for local development." >&2
  exit 1
fi
