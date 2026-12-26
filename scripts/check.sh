#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

FAST=0
RUN_SANITIZERS=0
SKIP_CLI=0
FILTER=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --fast) FAST=1; shift ;;
    --sanitizers) RUN_SANITIZERS=1; shift ;;
    --skip-cli) SKIP_CLI=1; shift ;;
    --filter|-k)
      [[ $# -ge 2 ]] || { echo "error: --filter requires a pattern" >&2; exit 1; }
      FILTER="$2"; shift 2
      ;;
    --help|-h)
      cat <<'EOF'
usage: ./scripts/check.sh [--fast] [--sanitizers] [--skip-cli] [--filter PAT]
  --fast        rapid dev loop: check, lint, VM release tests (~8s)
  --sanitizers  also run --guard, --ubsan, and --asan lanes
  --skip-cli    skip building/running CLI smoke and test_suite.sh
  --filter PAT  pass -k PAT to blood test lanes
EOF
      exit 0
      ;;
    *)
      echo "error: unknown flag '$1'" >&2
      exit 1
      ;;
  esac
done

if [[ -d "$HOME/.blood/bin" ]]; then
  export PATH="$HOME/.blood/bin:$PATH"
fi

if ! command -v blood >/dev/null 2>&1; then
  echo "error: 'blood' not found on PATH (expected ~/.blood/bin/blood)" >&2
  exit 1
fi

TMP_CLI="$(mktemp -d)"
trap 'rm -rf "$TMP_CLI"' EXIT

run_stage() {
  local label="$1"
  shift
  local t0 t1 elapsed
  t0="$(date +%s)"
  echo "==> $label"
  "$@"
  t1="$(date +%s)"
  elapsed=$((t1 - t0))
  printf "    [%ds] %s\n" "$elapsed" "$label"
}

TEST_ARGS=()
if [[ -n "$FILTER" ]]; then
  TEST_ARGS=(-k "$FILTER")
fi

echo "==> blood --version"
blood --version

run_stage "blood check" blood check
run_stage "blood lint" blood lint
run_stage "VM release tests" env BLOOD_TEST_VM=1 blood test --release "${TEST_ARGS[@]}"

if [[ "$FAST" -eq 1 ]]; then
  echo "ok: fast checks passed"
  exit 0
fi

# Default `--engine native --dev` hits a TLS link mismatch on NixOS-WSL
# (ld.bfd binutils 2.46 + clang 21). Release mode links cleanly everywhere.
run_stage "native release tests" blood test --engine native --release "${TEST_ARGS[@]}"

if [[ "$RUN_SANITIZERS" -eq 1 ]]; then
  run_stage "memory-guard lane" blood test --engine native --release --guard "${TEST_ARGS[@]}"
  run_stage "UBSan lane" blood test --engine native --release --ubsan "${TEST_ARGS[@]}"
  run_stage "ASan lane" blood test --engine native --release --asan "${TEST_ARGS[@]}"
  run_stage "VM fuzz lane" blood test --engine vm -k "fuzz:"
fi

if [[ "$SKIP_CLI" -eq 0 ]]; then
  smoke_clis() {
    blood build bloody_nix_hash.main --release -o "$TMP_CLI/bloody-nix-hash"
    printf 'abc' > "$TMP_CLI/abc.txt"
    "$TMP_CLI/bloody-nix-hash" --version >/dev/null
    local got_s256 got_b3 got_conv
    got_s256="$("$TMP_CLI/bloody-nix-hash" file --type sha256 --sri "$TMP_CLI/abc.txt")"
    test "$got_s256" = "sha256-ungWv48Bz+pBQUDeXa4iI7ADYaOWF3qctBD/YfIAFa0="
    got_b3="$("$TMP_CLI/bloody-nix-hash" file --type blake3 --sri "$TMP_CLI/abc.txt")"
    test "$got_b3" = "blake3-ZDezrDhGUTP/tjt1JzqNtUjFWEZdedsD/TWcbNW9nYU="
    got_conv="$("$TMP_CLI/bloody-nix-hash" convert --from sri --to base32 "$got_s256")"
    test "$got_conv" = "1b8m03r63zqhnjf7l5wnldhh7c134ap5vpj0850ymkq1iyzicy5s"
    ! "$TMP_CLI/bloody-nix-hash" path --type sha256 /dev/null 2>/dev/null
    ! "$TMP_CLI/bloody-nix-hash" bogus 2>/dev/null

    blood build bloody_nix_eval.main --release -o "$TMP_CLI/bloody-nix-eval"
    test "$("$TMP_CLI/bloody-nix-eval" --expr 'let x = 2; in { a = x + 3; b = [ 1 ] ++ [ 2 ]; }')" = "{ a = 5; b = [ 1 2 ]; }"
    test "$("$TMP_CLI/bloody-nix-eval" --json --expr 'let x = 2; in { a = x + 3; b = [ 1 ] ++ [ 2 ]; }')" = '{"a":5,"b":[1,2]}'
    ! "$TMP_CLI/bloody-nix-eval" --expr '1 / 0' 2>/dev/null

    blood build bloody_nix_store.main --release -o "$TMP_CLI/bloody-nix-store"
    "$TMP_CLI/bloody-nix-store" --version >/dev/null
    "$TMP_CLI/bloody-nix-store" --help >/dev/null
    ! "$TMP_CLI/bloody-nix-store" bogus 2>/dev/null
  }
  run_stage "CLI builds & smoke tests" smoke_clis
  run_stage "golden, negative-span, and differential test suite" \
    env BLOODY_NIX_EVAL="$TMP_CLI/bloody-nix-eval" BLOODY_NIX_HASH="$TMP_CLI/bloody-nix-hash" BLOODY_NIX_STORE="$TMP_CLI/bloody-nix-store" ./scripts/test_suite.sh
fi

check_scripts_and_docs() {
  for s in scripts/*.sh tests/integration/run.sh; do
    bash -n "$s"
  done
  if command -v python3 >/dev/null 2>&1; then
    for p in scripts/*.py .agents/hooks/*.py; do
      python3 -B -c "import py_compile, sys; py_compile.compile(sys.argv[1], cfile=sys.argv[2], doraise=True)" "$p" "$TMP_CLI/syntax.pyc"
    done
    python3 ./scripts/sync_stats.py --check
    python3 -B ./scripts/test_hooks.py
    python3 - <<'PY'
import re, xml.etree.ElementTree as ET
ET.parse("docs/assets/bloody-nix-logo.svg")
html = open("docs/index.html", encoding="utf-8").read()
scripts = re.findall(r"<script[^>]*>(.*?)</script>", html, re.S)
assert scripts, "docs/index.html missing inline script"
print(f"docs assets ok: SVG valid, {len(scripts)} script block(s)")
PY
    if command -v node >/dev/null 2>&1; then
      python3 - "$TMP_CLI/bnix_ci_pages.js" <<'PY'
import re, sys
html = open("docs/index.html", encoding="utf-8").read()
open(sys.argv[1], "w", encoding="utf-8").write("\n".join(re.findall(r"<script[^>]*>(.*?)</script>", html, re.S)))
PY
      node --check "$TMP_CLI/bnix_ci_pages.js"
      echo "inline JS ok"
    fi
  fi
}
run_stage "scripts, docs & asset checks" check_scripts_and_docs
run_stage "coverage & smell audit" ./scripts/coverage_audit.sh

echo "ok: all checks passed"
