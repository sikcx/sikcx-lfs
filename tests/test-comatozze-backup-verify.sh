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
# Catalog reports valid and damaged backups without modifying either.
catalog="$tmp/catalog"
good="$catalog/comatozze-migration-good"
bad="$catalog/comatozze-migration-damaged"
mkdir -p "$good/input"
printf 'catalog test\\n' > "$good/input/example.txt"
tar -czf "$good/home-data.tar.gz" -C "$good/input" .
printf 'Comatozze catalog test\\n' > "$good/manifest.txt"
(cd "$good" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
cp -a "$good" "$bad"
printf 'tamper' >> "$bad/home-data.tar.gz"
if catalog_output="$("$ROOT/bin/comatozze-migrate" catalog "$catalog")"; then
  echo 'Catalog unexpectedly returned success despite a damaged backup' >&2
  exit 1
fi
grep -q 'comatozze-migration-good.*VERIFIED' <<<"$catalog_output"
grep -q 'comatozze-migration-damaged.*NEEDS REVIEW' <<<"$catalog_output"
grep -q 'Catalog is read-only' <<<"$catalog_output"

# Symlinked mandatory payloads must not be accepted.
mv "$backup/manifest.txt" "$backup/manifest-real.txt"
ln -s "$backup/manifest-real.txt" "$backup/manifest.txt"
if "$ROOT/bin/comatozze-migrate" verify "$backup" >/dev/null 2>&1; then
  echo 'Symlinked manifest unexpectedly passed verification' >&2
  exit 1
fi
rm "$backup/manifest.txt"
mv "$backup/manifest-real.txt" "$backup/manifest.txt"
(cd "$backup" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)

# Duplicate checksum entries are rejected.
cp "$backup/SHA256SUMS" "$tmp/checksums.original"
cat "$backup/SHA256SUMS" > "$tmp/checksums.duplicate"
cat "$tmp/checksums.duplicate" >> "$tmp/checksums.duplicate.copy"
cat "$tmp/checksums.duplicate.copy" > "$backup/SHA256SUMS"
if "$ROOT/bin/comatozze-migrate" verify "$backup" >/dev/null 2>&1; then
  echo 'Duplicate checksum entries unexpectedly passed verification' >&2
  exit 1
fi
mv "$tmp/checksums.original" "$backup/SHA256SUMS"

# A symlink in a tar archive cannot escape the extraction root.
mkdir -p "$tmp/unsafe/home"
ln -s ../../outside "$tmp/unsafe/home/escape"
tar -czf "$tmp/unsafe.tar.gz" -C "$tmp/unsafe" .
cp "$tmp/unsafe.tar.gz" "$backup/home-data.tar.gz"
(cd "$backup" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
if "$ROOT/bin/comatozze-migrate" verify "$backup" >/dev/null 2>&1; then
  echo 'Archive with escaping symlink unexpectedly passed verification' >&2
  exit 1
fi

echo 'Comatozze backup verification and catalog tests passed.'
