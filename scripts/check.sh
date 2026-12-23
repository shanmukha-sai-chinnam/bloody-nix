#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ -d "$HOME/.blood/bin" ]]; then
  export PATH="$HOME/.blood/bin:$PATH"
fi

if ! command -v blood >/dev/null 2>&1; then
  echo "error: 'blood' not found on PATH (expected ~/.blood/bin/blood)" >&2
  exit 1
fi

echo "==> blood --version"
blood --version

echo "==> blood check"
blood check

echo "==> blood lint"
blood lint

echo "==> BLOOD_TEST_VM=1 blood test --release (VM lane for pure tests, native for host tests)"
BLOOD_TEST_VM=1 blood test --release

# Default `--engine native --dev` hits a TLS link mismatch on NixOS-WSL
# (ld.bfd binutils 2.46 + clang 21). Release mode links cleanly everywhere.
echo "==> blood test --engine native --release"
blood test --engine native --release

echo "ok: all checks passed"
