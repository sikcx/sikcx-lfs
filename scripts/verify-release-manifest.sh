#!/usr/bin/env bash
set -Eeuo pipefail
usage(){ echo "Usage: $0 MANIFEST.json [--public-key KEY] [--allow-unsigned]"; }
[[ $# -ge 1 ]] || { usage >&2; exit 2; }
MANIFEST="$1"; shift
PUBKEY="${COMATOZZE_RELEASE_PUBLIC_KEY:-/usr/share/comatozze/release.pub}"
ALLOW_UNSIGNED=0
while (($#)); do case "$1" in --public-key) (($# >= 2)) || { usage >&2; exit 2; }; PUBKEY="$2"; shift 2 ;; --allow-unsigned) ALLOW_UNSIGNED=1; shift ;; *) usage >&2; exit 2 ;; esac; done
[[ -s "$MANIFEST" ]] || { echo "ERROR: manifest missing or empty." >&2; exit 1; }
for cmd in python3 sha256sum; do command -v "$cmd" >/dev/null 2>&1 || { echo "ERROR: $cmd is required." >&2; exit 1; }; done
python3 - "$MANIFEST" <<'PY'
import json,sys
try: d=json.load(open(sys.argv[1],encoding="utf-8"))
except Exception as e: raise SystemExit(f"ERROR: invalid JSON manifest: {e}")
required=("schema","product","version","channel","architecture","source_commit","artifacts","package_profile","signature")
missing=[k for k in required if k not in d]
if missing: raise SystemExit("ERROR: missing fields: "+", ".join(missing))
if d["schema"]!="comatozze.release.v1" or d["product"]!="Comatozze OS": raise SystemExit("ERROR: unsupported release manifest identity/schema")
if d["channel"] not in ("nightly","testing","stable"): raise SystemExit("ERROR: invalid release channel")
if not isinstance(d["artifacts"],list) or not d["artifacts"]: raise SystemExit("ERROR: manifest has no artifacts")
for a in d["artifacts"]:
 if not isinstance(a.get("sha256"),str) or len(a["sha256"])!=64: raise SystemExit("ERROR: invalid artifact SHA-256")
 if not isinstance(a.get("size_bytes"),int) or a["size_bytes"]<=0: raise SystemExit("ERROR: invalid artifact size")
print(f"Manifest structure OK: Comatozze OS {d['version']} ({d['channel']})")
PY
sig="$MANIFEST.minisig"
if [[ -s "$sig" ]]; then
 command -v minisign >/dev/null 2>&1 || { echo "ERROR: minisign is required to verify signed metadata." >&2; exit 1; }
 [[ -r "$PUBKEY" ]] || { echo "ERROR: trusted public key not found: $PUBKEY" >&2; exit 1; }
 minisign -V -m "$MANIFEST" -x "$sig" -p "$PUBKEY"
elif (( ALLOW_UNSIGNED )); then echo "WARNING: accepting unsigned development metadata by explicit request."
else echo "ERROR: release manifest has no detached signature. Use --allow-unsigned only for local development." >&2; exit 1; fi
python3 - "$MANIFEST" <<'PY'
import hashlib,json,pathlib,sys
d=json.load(open(sys.argv[1],encoding="utf-8")); base=pathlib.Path(sys.argv[1]).resolve().parent
for a in d["artifacts"]:
 p=base/a["name"]
 if not p.is_file(): raise SystemExit(f"ERROR: artifact missing: {p}")
 if p.stat().st_size!=a["size_bytes"]: raise SystemExit(f"ERROR: artifact size mismatch: {p.name}")
 if hashlib.sha256(p.read_bytes()).hexdigest()!=a["sha256"]: raise SystemExit(f"ERROR: artifact digest mismatch: {p.name}")
 print(f"Artifact verified: {p.name}")
PY
