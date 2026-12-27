#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
bash -n bash "$ROOT/bin/comatozze"
bash "$ROOT/bin/comatozze" --help | grep -q 'Comatozze OS'
bash "$ROOT/bin/comatozze" --help | grep -q 'backup schedule'
bash "$ROOT/bin/comatozze" --help | grep -q 'diagnostics'
bash "$ROOT/bin/comatozze" --help | grep -q 'performance'
if bash "$ROOT/bin/comatozze" unknown >/dev/null 2>&1; then exit 1; fi
if bash "$ROOT/bin/comatozze" update --bad >/dev/null 2>&1; then exit 1; fi
if bash "$ROOT/bin/comatozze" backup schedule "$HOME/unsafe" >/dev/null 2>&1; then exit 1; fi
if bash "$ROOT/bin/comatozze" kernels extra >/dev/null 2>&1; then exit 1; fi
echo "Comatozze toolkit tests passed"
