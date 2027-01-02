#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
command -v git >/dev/null 2>&1 || { echo "git is required" >&2; exit 1; }

# Construct the retired project token in two pieces so this audit does not
# contain the token it is checking for.
legacy_name="goo""n"

if git -C "$ROOT" grep -n -I -i "$legacy_name" -- .; then
  echo "Legacy project branding remains in tracked file contents." >&2
  exit 1
fi
if git -C "$ROOT" ls-files | grep -i "$legacy_name"; then
  echo "Legacy project branding remains in tracked file paths." >&2
  exit 1
fi

echo "Comatozze OS branding audit passed."
