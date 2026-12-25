#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "==> bloody-nix crate & test coverage"
for d in crates/nix-util crates/nix-util-os crates/nix-store crates/nix-store-os crates/nix-expr; do
  mods="$(find "$d" -maxdepth 1 -type f -name '*.blood' ! -name '*_tests.blood' ! -name 'lib.blood' ! -name 'package.blood' | wc -l | tr -d ' ')"
  tests="$(grep -rn '^test "' "$d"/*_tests.blood 2>/dev/null | wc -l | tr -d ' ')"
  printf "  %-20s %3s modules   %3s tests\n" "$d" "$mods" "$tests"
done

echo "==> fixture counts (tests/)"
eval_pos="$(find tests/eval -name '*.nix' ! -name 'err_*.nix' | wc -l | tr -d ' ')"
eval_err="$(find tests/eval -name 'err_*.nix' | wc -l | tr -d ' ')"
parse_err="$(find tests/parse -name 'err_*.nix' | wc -l | tr -d ' ')"
store_fx="$(find tests/store -type f | wc -l | tr -d ' ')"
printf "  eval positive=%s  eval negative=%s  parse span negative=%s  store fixtures=%s\n" \
  "$eval_pos" "$eval_err" "$parse_err" "$store_fx"

echo "==> upstream C++ inventory (upstream/nix)"
if [[ -d upstream/nix/src ]]; then
  for sub in libutil libstore libexpr; do
    if [[ -d "upstream/nix/src/$sub" ]]; then
      cc_n="$(find "upstream/nix/src/$sub" -maxdepth 1 -name '*.cc' | wc -l | tr -d ' ')"
      printf "  upstream %-10s %3s top-level .cc files\n" "$sub" "$cc_n"
    fi
  done
else
  echo "  (upstream/nix not present)"
fi

echo "==> modules without dedicated *_tests.blood (excluding misc_unit_tests coverage)"
missing=0
for d in crates/nix-util crates/nix-util-os crates/nix-store crates/nix-store-os crates/nix-expr; do
  for f in "$d"/*.blood; do
    case "$f" in *_tests.blood|*/lib.blood|*/package.blood) continue ;; esac
    if [[ ! -f "${f%.blood}_tests.blood" ]]; then
      echo "  $f"
      missing=$((missing + 1))
    fi
  done
done
echo "  total without own *_tests.blood: $missing"

echo "==> static smell scan"
smells="$(grep -rnE "TODO|FIXME|HACK" crates/ tests/ 2>/dev/null | wc -l | tr -d ' ' || true)"
asserts="$(grep -rnE '^[[:space:]]*assert ' crates/*/*.blood 2>/dev/null | grep -v '_tests\.blood:' | wc -l | tr -d ' ' || true)"
printf "  TODO/FIXME/HACK=%s  non-test assert=%s\n" "$smells" "$asserts"
