#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
printf 'Comatozze ISO test payload\n' > "$tmp/comatozze.iso"
python3 - "$tmp" "$ROOT" <<'PY'
import hashlib,json,pathlib,sys
p=pathlib.Path(sys.argv[1]); root=pathlib.Path(sys.argv[2]); iso=p/"comatozze.iso"; raw=iso.read_bytes(); profile=root/"iso/packages.x86_64"
d={
 "schema":"comatozze.release.v1","product":"Comatozze OS","version":"0.1.0-dev",
 "channel":"nightly","architecture":"x86_64","source_commit":"a"*40,
 "artifacts":[{"name":iso.name,"size_bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest()}],
 "package_profile":{"path":"iso/packages.x86_64","sha256":hashlib.sha256(profile.read_bytes()).hexdigest(),"packages":[x.strip() for x in profile.read_text().splitlines() if x.strip() and not x.lstrip().startswith("#")]},
 "signature":{"format":"minisign-detached","file":"manifest.json.minisig","required_for_distribution":True}
}
(p/"manifest.json").write_text(json.dumps(d),encoding="utf-8")
PY
"$ROOT/scripts/verify-release-manifest.sh" "$tmp/manifest.json" --allow-unsigned > "$tmp/valid.out"
grep -q 'Artifact verified: comatozze.iso' "$tmp/valid.out"
python3 - "$tmp/manifest.json" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["artifacts"][0]["name"]="../outside.iso"; json.dump(d,open(p,"w"))
PY
if "$ROOT/scripts/verify-release-manifest.sh" "$tmp/manifest.json" --allow-unsigned >/dev/null 2>&1; then
  echo 'Path-traversal artifact name unexpectedly passed validation' >&2; exit 1
fi
python3 - "$tmp/manifest.json" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["artifacts"][0]["name"]="comatozze.iso"; d["artifacts"][0]["sha256"]="not-a-digest"; json.dump(d,open(p,"w"))
PY
if "$ROOT/scripts/verify-release-manifest.sh" "$tmp/manifest.json" --allow-unsigned >/dev/null 2>&1; then
  echo 'Malformed artifact digest unexpectedly passed validation' >&2; exit 1
fi

# Duplicate package names and mismatched signature metadata are rejected.
python3 - "$tmp/manifest.json" "$ROOT" <<'PY'
import hashlib,json,pathlib,sys
p=pathlib.Path(sys.argv[1]); root=pathlib.Path(sys.argv[2]); d=json.loads(p.read_text())
profile=root/"iso/packages.x86_64"
packages=[x.strip() for x in profile.read_text().splitlines() if x.strip() and not x.lstrip().startswith("#")]
d["artifacts"][0]["sha256"]=hashlib.sha256((p.parent/"comatozze.iso").read_bytes()).hexdigest()
d["package_profile"]["packages"]=packages+[packages[0]]
d["package_profile"]["sha256"]=hashlib.sha256(profile.read_bytes()).hexdigest()
p.write_text(json.dumps(d))
PY
if "$ROOT/scripts/verify-release-manifest.sh" "$tmp/manifest.json" --allow-unsigned >/dev/null 2>&1; then
  echo 'Duplicate package names unexpectedly passed validation' >&2; exit 1
fi
python3 - "$tmp/manifest.json" "$ROOT" <<'PY'
import hashlib,json,pathlib,sys
p=pathlib.Path(sys.argv[1]); root=pathlib.Path(sys.argv[2]); d=json.loads(p.read_text())
profile=root/"iso/packages.x86_64"
d["artifacts"][0]["sha256"]=hashlib.sha256((p.parent/"comatozze.iso").read_bytes()).hexdigest()
d["package_profile"]["packages"]=[x.strip() for x in profile.read_text().splitlines() if x.strip() and not x.lstrip().startswith("#")]
d["package_profile"]["sha256"]=hashlib.sha256(profile.read_bytes()).hexdigest()
d["signature"]["file"]="wrong-name.minisig"
p.write_text(json.dumps(d))
PY
if "$ROOT/scripts/verify-release-manifest.sh" "$tmp/manifest.json" --allow-unsigned >/dev/null 2>&1; then
  echo 'Mismatched signature filename unexpectedly passed validation' >&2; exit 1
fi


# Duplicate package names and mismatched signature metadata are rejected.
python3 - "$tmp/manifest.json" "$ROOT" <<'PY'
import hashlib,json,pathlib,sys
p=pathlib.Path(sys.argv[1]); root=pathlib.Path(sys.argv[2]); d=json.loads(p.read_text())
profile=root/"iso/packages.x86_64"
packages=[x.strip() for x in profile.read_text().splitlines() if x.strip() and not x.lstrip().startswith("#")]
d["package_profile"]["packages"]=packages+[packages[0]]
d["package_profile"]["sha256"]=hashlib.sha256(profile.read_bytes()).hexdigest()
p.write_text(json.dumps(d))
PY
if "$ROOT/scripts/verify-release-manifest.sh" "$tmp/manifest.json" --allow-unsigned >/dev/null 2>&1; then
  echo 'Duplicate package names unexpectedly passed validation' >&2; exit 1
fi
python3 - "$tmp/manifest.json" "$ROOT" <<'PY'
import hashlib,json,pathlib,sys
p=pathlib.Path(sys.argv[1]); root=pathlib.Path(sys.argv[2]); d=json.loads(p.read_text())
profile=root/"iso/packages.x86_64"
d["package_profile"]["packages"]=[x.strip() for x in profile.read_text().splitlines() if x.strip() and not x.lstrip().startswith("#")]
d["package_profile"]["sha256"]=hashlib.sha256(profile.read_bytes()).hexdigest()
d["signature"]["file"]="wrong-name.minisig"
p.write_text(json.dumps(d))
PY
if "$ROOT/scripts/verify-release-manifest.sh" "$tmp/manifest.json" --allow-unsigned >/dev/null 2>&1; then
  echo 'Mismatched signature filename unexpectedly passed validation' >&2; exit 1
fi

echo 'Comatozze release manifest validation tests passed.'
