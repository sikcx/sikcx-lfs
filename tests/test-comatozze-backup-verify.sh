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
  echo 'Checksum-corrupted archive unexpectedly passed verification' >&2
  exit 1
fi

# Re-sign the modified bytes in the test manifest: verification must still
# reject an archive whose checksum is valid but whose gzip/tar stream is broken.
(cd "$backup" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
if "$ROOT/bin/comatozze-migrate" verify "$backup" >/dev/null 2>&1; then
  echo 'Unreadable archive with matching checksum unexpectedly passed verification' >&2
  exit 1
fi

# A checksum manifest must cover both mandatory payloads, not merely exist.
tar -czf "$backup/home-data.tar.gz" -C "$backup/input" .
(cd "$backup" && sha256sum manifest.txt > SHA256SUMS)
if "$ROOT/bin/comatozze-migrate" verify "$backup" >/dev/null 2>&1; then
  echo 'Backup missing its home archive checksum unexpectedly passed verification' >&2
  exit 1
fi
: > "$backup/SHA256SUMS"
if "$ROOT/bin/comatozze-migrate" verify "$backup" >/dev/null 2>&1; then
  echo 'Empty checksum manifest unexpectedly passed verification' >&2
  exit 1
fi
echo 'Comatozze backup verification tests passed.'
