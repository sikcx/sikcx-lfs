#!/usr/bin/env bash
set -Eeuo pipefail
usage(){ echo "Usage: $0 MANIFEST.json [--public-key KEY] [--allow-unsigned]"; }
[[ $# -ge 1 ]] || { usage >&2; exit 2; }
MANIFEST="$1"; shift
PUBKEY="${COMATOZZE_RELEASE_PUBLIC_KEY:-/usr/share/comatozze/release.pub}"
ALLOW_UNSIGNED=0
while (($#)); do
  case "$1" in
    --public-key) (($# >= 2)) || { usage >&2; exit 2; }; PUBKEY="$2"; shift 2 ;;
    --allow-unsigned) ALLOW_UNSIGNED=1; shift ;;
    *) usage >&2; exit 2 ;;
  esac
done
[[ -s "$MANIFEST" ]] || { echo "ERROR: manifest missing or empty." >&2; exit 1; }
for cmd in python3 sha256sum; do command -v "$cmd" >/dev/null 2>&1 || { echo "ERROR: $cmd is required." >&2; exit 1; }; done
python3 - "$MANIFEST" <<'PY'
import json, pathlib, re, sys
try:
    d=json.load(open(sys.argv[1],encoding="utf-8"))
except Exception as e:
    raise SystemExit(f"ERROR: invalid JSON manifest: {e}")
required=("schema","product","version","channel","architecture","source_commit","artifacts","package_profile","signature")
missing=[k for k in required if k not in d]
if missing:
    raise SystemExit("ERROR: missing fields: "+", ".join(missing))
if d["schema"]!="comatozze.release.v1" or d["product"]!="Comatozze OS":
    raise SystemExit("ERROR: unsupported release manifest identity/schema")
if d["channel"] not in ("nightly","testing","stable"):
    raise SystemExit("ERROR: invalid release channel")
if not isinstance(d["version"],str) or not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.+_-]*",d["version"]):
    raise SystemExit("ERROR: invalid release version")
if not isinstance(d["architecture"],str) or not re.fullmatch(r"[A-Za-z0-9_-]+",d["architecture"]):
    raise SystemExit("ERROR: invalid architecture")
if not isinstance(d["source_commit"],str) or not (d["source_commit"]=="unknown" or re.fullmatch(r"[0-9a-f]{40}",d["source_commit"])):
    raise SystemExit("ERROR: invalid source commit")
if not isinstance(d["artifacts"],list) or not d["artifacts"]:
    raise SystemExit("ERROR: manifest has no artifacts")
seen=set()
for a in d["artifacts"]:
    if not isinstance(a,dict):
        raise SystemExit("ERROR: invalid artifact entry")
    name=a.get("name")
    if not isinstance(name,str) or name in ("",".","..") or pathlib.PurePath(name).name!=name or "/" in name or "\\" in name:
        raise SystemExit("ERROR: unsafe artifact filename")
    if name in seen:
        raise SystemExit("ERROR: duplicate artifact filename")
    seen.add(name)
    if not isinstance(a.get("sha256"),str) or not re.fullmatch(r"[0-9a-f]{64}",a["sha256"]):
        raise SystemExit("ERROR: invalid artifact SHA-256")
    if type(a.get("size_bytes")) is not int or a["size_bytes"]<=0:
        raise SystemExit("ERROR: invalid artifact size")
profile=d["package_profile"]
if not isinstance(profile,dict) or not isinstance(profile.get("path"),str) or pathlib.PurePosixPath(profile["path"]).is_absolute() or ".." in pathlib.PurePosixPath(profile["path"]).parts:
    raise SystemExit("ERROR: invalid package profile path")
if not re.fullmatch(r"[0-9a-f]{64}",str(profile.get("sha256",""))):
    raise SystemExit("ERROR: invalid package profile SHA-256")
if not isinstance(profile.get("packages"),list) or not all(isinstance(p,str) and p and "\\n" not in p for p in profile["packages"]):
    raise SystemExit("ERROR: invalid package profile list")
sig=d["signature"]
if not isinstance(sig,dict) or sig.get("format")!="minisign-detached" or not isinstance(sig.get("file"),str) or pathlib.PurePath(sig["file"]).name!=sig["file"]:
    raise SystemExit("ERROR: invalid signature metadata")
print(f"Manifest structure OK: Comatozze OS {d['version']} ({d['channel']})")
PY
sig="$MANIFEST.minisig"
if [[ -s "$sig" ]]; then
  command -v minisign >/dev/null 2>&1 || { echo "ERROR: minisign is required to verify signed metadata." >&2; exit 1; }
  [[ -r "$PUBKEY" ]] || { echo "ERROR: trusted public key not found: $PUBKEY" >&2; exit 1; }
  minisign -V -m "$MANIFEST" -x "$sig" -p "$PUBKEY"
elif (( ALLOW_UNSIGNED )); then
  echo "WARNING: accepting unsigned development metadata by explicit request."
else
  echo "ERROR: release manifest has no detached signature. Use --allow-unsigned only for local development." >&2
  exit 1
fi
python3 - "$MANIFEST" <<'PY'
import hashlib,json,pathlib,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
base=pathlib.Path(sys.argv[1]).resolve().parent
for a in d["artifacts"]:
    p=base/a["name"]
    if not p.is_file(): raise SystemExit(f"ERROR: artifact missing: {p.name}")
    if p.stat().st_size!=a["size_bytes"]: raise SystemExit(f"ERROR: artifact size mismatch: {p.name}")
    h=hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda:f.read(1024*1024),b""): h.update(chunk)
    if h.hexdigest()!=a["sha256"]: raise SystemExit(f"ERROR: artifact digest mismatch: {p.name}")
    print(f"Artifact verified: {p.name}")
PY
