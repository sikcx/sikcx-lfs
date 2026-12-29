#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
bash "$ROOT/scripts/install-comatozze-identity.sh" "$TMP/root"
[[ -f "$TMP/root/usr/lib/os-release" ]]
grep -q '^NAME="Comatozze OS"$' "$TMP/root/usr/lib/os-release"
grep -q '^ID=comatozze$' "$TMP/root/usr/lib/os-release"
[[ -L "$TMP/root/etc/os-release" ]]
[[ "$(readlink "$TMP/root/etc/os-release")" == "../usr/lib/os-release" ]]
[[ "$(cat "$TMP/root/etc/hostname")" == "comatozze-live" ]]
grep -q 'Comatozze OS' "$TMP/root/etc/issue"
grep -q 'comatozze status' "$TMP/root/etc/motd"
echo "Comatozze OS identity tests passed."
