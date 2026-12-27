#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
backup="$tmp/backup"
mkdir -p "$backup/input"
printf 'test file\\n' > "$backup/input/example.txt"
tar -czf "$backup/home-data.tar.gz" -C "$backup/input" .
printf 'Comatozze test backup\\n' > "$backup/manifest.txt"
(cd "$backup" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
output="$("$ROOT/bin/comatozze-migrate" verify "$backup")"
grep -q 'verification: PASS' <<<"$output"
printf 'corruption' >> "$backup/home-data.tar.gz"
if "$ROOT/bin/comatozze-migrate" verify "$backup" >/dev/null 2>&1; then
  echo 'Corrupted archive unexpectedly passed verification' >&2
  exit 1
fi
echo 'Comatozze backup verification tests passed.'
