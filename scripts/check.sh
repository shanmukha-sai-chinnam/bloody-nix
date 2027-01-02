#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

FAST=0
RUN_SANITIZERS=0
SKIP_CLI=0
SKIP_VM=0
PREBUILT_DIR=""
FILTER=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --fast) FAST=1; shift ;;
    --sanitizers) RUN_SANITIZERS=1; shift ;;
    --skip-cli) SKIP_CLI=1; shift ;;
    --skip-vm) SKIP_VM=1; shift ;;
    --prebuilt-dir)
      [[ $# -ge 2 ]] || { echo "error: --prebuilt-dir requires a path" >&2; exit 1; }
      PREBUILT_DIR="$2"; shift 2
      ;;
    --filter|-k)
      [[ $# -ge 2 ]] || { echo "error: --filter requires a pattern" >&2; exit 1; }
      FILTER="$2"; shift 2
      ;;
    --help|-h)
      cat <<'EOF'
usage: ./scripts/check.sh [--fast] [--sanitizers] [--skip-cli] [--skip-vm] [--prebuilt-dir DIR] [--filter PAT]
  --fast              rapid dev loop: check, lint, VM release tests (~8s)
  --sanitizers        also run --guard, --ubsan, and --asan lanes
  --skip-cli          skip building/running CLI smoke and test_suite.sh
  --skip-vm           skip VM release tests (for CI when vm-tests runs in parallel)
  --prebuilt-dir DIR  reuse prebuilt release binaries instead of rebuilding CLIs
  --filter PAT        pass -k PAT to blood test lanes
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
if [[ "$SKIP_VM" -eq 0 ]]; then
  run_stage "VM release tests" env BLOOD_TEST_VM=1 blood test --release "${TEST_ARGS[@]}"
fi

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
  HASH_BIN="$TMP_CLI/bloody-nix-hash"
  EVAL_BIN="$TMP_CLI/bloody-nix-eval"
  STORE_BIN="$TMP_CLI/bloody-nix-store"
  COREUTILS_BIN=""
  if [[ -n "$PREBUILT_DIR" ]]; then
    HASH_BIN="$PREBUILT_DIR/bloody-nix-hash"
    EVAL_BIN="$PREBUILT_DIR/bloody-nix-eval"
    STORE_BIN="$PREBUILT_DIR/bloody-nix-store"
    COREUTILS_BIN="$PREBUILT_DIR/bloody-coreutils"
  fi

  smoke_clis() {
    if [[ -z "$PREBUILT_DIR" ]]; then
      blood build bloody_nix_hash.main --release -o "$HASH_BIN"
    else
      test -x "$HASH_BIN" || { echo "error: missing prebuilt $HASH_BIN" >&2; exit 1; }
    fi
    printf 'abc' > "$TMP_CLI/abc.txt"
    "$HASH_BIN" --version >/dev/null
    local got_s256 got_b3 got_conv
    got_s256="$("$HASH_BIN" file --type sha256 --sri "$TMP_CLI/abc.txt")"
    test "$got_s256" = "sha256-ungWv48Bz+pBQUDeXa4iI7ADYaOWF3qctBD/YfIAFa0="
    got_b3="$("$HASH_BIN" file --type blake3 --sri "$TMP_CLI/abc.txt")"
    test "$got_b3" = "blake3-ZDezrDhGUTP/tjt1JzqNtUjFWEZdedsD/TWcbNW9nYU="
    got_conv="$("$HASH_BIN" convert --from sri --to base32 "$got_s256")"
    test "$got_conv" = "1b8m03r63zqhnjf7l5wnldhh7c134ap5vpj0850ymkq1iyzicy5s"
    ! "$HASH_BIN" path --type sha256 /dev/null 2>/dev/null
    ! "$HASH_BIN" bogus 2>/dev/null

    if [[ -z "$PREBUILT_DIR" ]]; then
      blood build bloody_nix_eval.main --release -o "$EVAL_BIN"
    else
      test -x "$EVAL_BIN" || { echo "error: missing prebuilt $EVAL_BIN" >&2; exit 1; }
    fi
    test "$("$EVAL_BIN" --expr 'let x = 2; in { a = x + 3; b = [ 1 ] ++ [ 2 ]; }')" = "{ a = 5; b = [ 1 2 ]; }"
    test "$("$EVAL_BIN" --json --expr 'let x = 2; in { a = x + 3; b = [ 1 ] ++ [ 2 ]; }')" = '{"a":5,"b":[1,2]}'
    ! "$EVAL_BIN" --expr '1 / 0' 2>/dev/null

    if [[ -z "$PREBUILT_DIR" ]]; then
      blood build bloody_nix_store.main --release -o "$STORE_BIN"
    else
      test -x "$STORE_BIN" || { echo "error: missing prebuilt $STORE_BIN" >&2; exit 1; }
    fi
    "$STORE_BIN" --version >/dev/null
    "$STORE_BIN" --help >/dev/null
    ! "$STORE_BIN" bogus 2>/dev/null
  }
  run_stage "CLI builds & smoke tests" smoke_clis
  run_stage "golden, negative-span, and differential test suite" \
    env BLOODY_NIX_EVAL="$EVAL_BIN" BLOODY_NIX_HASH="$HASH_BIN" BLOODY_NIX_STORE="$STORE_BIN" BLOODY_COREUTILS="$COREUTILS_BIN" ./scripts/test_suite.sh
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
import xml.etree.ElementTree as ET
ET.parse("docs/assets/bloody-nix-logo.svg")
print("docs assets ok: SVG valid")
PY
  fi
}
run_stage "scripts, docs & asset checks" check_scripts_and_docs
run_stage "coverage & smell audit" ./scripts/coverage_audit.sh

if [[ "$SKIP_CLI" -eq 0 && "$SKIP_VM" -eq 0 && -z "$FILTER" ]]; then
  python3 -B ./scripts/verify_stamp.py write
fi

echo "ok: all checks passed"
