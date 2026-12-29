#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/build-iso.yml"
BUILDER="$ROOT/scripts/build-comatozze-iso.sh"

[[ -f "$WORKFLOW" && ! -L "$WORKFLOW" ]] || {
  echo "ERROR: development ISO workflow is missing or symlinked." >&2
  exit 1
}
[[ -f "$BUILDER" && ! -L "$BUILDER" ]] || {
  echo "ERROR: ISO build driver is missing or symlinked." >&2
  exit 1
}

grep -Fq 'permissions:' "$WORKFLOW"
grep -Fq 'contents: read' "$WORKFLOW"
grep -Fq 'COMATOZZE_CHANNEL: nightly' "$WORKFLOW"
grep -Fq 'verify-release-manifest.sh' "$WORKFLOW"
grep -Fq 'sha256sum --check' "$WORKFLOW"
grep -Fq 'NOPASSWD: /usr/bin/mkarchiso' "$WORKFLOW"
grep -Fq 'visudo -cf' "$WORKFLOW"
grep -Fq 'Enable it before the full sync/upgrade' "$WORKFLOW"
grep -Fq 'multilib' "$WORKFLOW"
grep -Fq "if grep -q.*multilib" "$WORKFLOW"
grep -Fq "Include = /etc/pacman.d/mirrorlist" "$WORKFLOW"
grep -Fq 'sudo mkarchiso' "$BUILDER"

if grep -Eq 'NOPASSWD:[[:space:]]*ALL|builder[[:space:]]+ALL=\(ALL\)' "$WORKFLOW"; then
  echo "ERROR: builder sudo permissions are broader than the ISO builder requires." >&2
  exit 1
fi

if grep -Fq 'sudo -v' "$BUILDER"; then
  echo "ERROR: command-scoped sudo must not pre-authenticate an unrestricted command." >&2
  exit 1
fi

if grep -Eq 'gh release create|COMATOZZE_CHANNEL:[[:space:]]*(stable|testing)' "$WORKFLOW"; then
  echo "ERROR: development workflow must not publish stable/testing releases." >&2
  exit 1
fi

echo "Comatozze development ISO workflow safety checks passed."
