#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
output="$(bash "$ROOT/scripts/setup-arch-test-host.sh" --help)"
grep -q -- '--install' <<<"$output"
grep -q 'qemu-system-x86' <<<"$output"
if bash "$ROOT/scripts/setup-arch-test-host.sh" --unknown >/dev/null 2>&1; then
  echo "FAIL: unknown option was accepted" >&2
  exit 1
fi
echo "PASS: Arch/CachyOS host setup helper CLI"
