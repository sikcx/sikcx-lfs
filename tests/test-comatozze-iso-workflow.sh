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
grep -Fq 'cancel-in-progress: true' "$WORKFLOW" || { echo "Stale ISO builds must be cancelled for the latest source revision." >&2; exit 1; }
grep -Fq 'contents: read' "$WORKFLOW"
grep -Fq 'COMATOZZE_CHANNEL: nightly' "$WORKFLOW"
grep -Fq 'verify-release-manifest.sh' "$WORKFLOW"
grep -Fq 'sha256sum --check' "$WORKFLOW"
grep -Fq 'Refusing unsafe checksum destination' "$BUILDER"
grep -Fq 'mv -f -- "$checksum_tmp" "$ISO.sha256"' "$BUILDER"
if grep -Fq 'Checksum output already exists' "$BUILDER"; then
  echo "ERROR: a previous checksum must not block rebuilding the same ISO filename." >&2
  exit 1
fi
grep -Fq 'NOPASSWD: /usr/bin/mkarchiso' "$WORKFLOW"
grep -Fq 'visudo -cf' "$WORKFLOW"
grep -Fq 'multilib' "$WORKFLOW"
grep -Fq 'if ! grep -Fxq "[multilib]"' "$WORKFLOW"
grep -Fq '/etc/pacman.d/mirrorlist' "$WORKFLOW"
grep -Fq 'sudo mkarchiso' "$BUILDER"
grep -Fq -- '--memory 4096' "$WORKFLOW" || { echo "ISO workflow must test KDE startup with realistic guest memory." >&2; exit 1; }
if grep -Fq -- '--memory 2048' "$WORKFLOW"; then
  echo "ERROR: do not gate the supported KDE desktop on an undersized 2 GiB CI guest." >&2
  exit 1
fi
grep -Fq 'comatozze-qemu-installer-lab.sh' "$WORKFLOW" || { echo "ISO workflow must run the real installer integration lab." >&2; exit 1; }
grep -Fq 'out/installer-lab/*.ppm' "$WORKFLOW" || { echo "Installer screenshots must be retained as CI artifacts." >&2; exit 1; }
grep -Fq 'if: always()' "$WORKFLOW" || { echo "VM diagnostics must upload even when a test fails." >&2; exit 1; }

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
