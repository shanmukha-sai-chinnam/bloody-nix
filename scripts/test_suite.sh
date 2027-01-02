#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

RUN_FUZZ=0
for arg in "$@"; do
  case "$arg" in
    --fuzz) RUN_FUZZ=1 ;;
    --help|-h)
      echo "usage: ./scripts/test_suite.sh [--fuzz]"
      exit 0
      ;;
    *)
      echo "error: unknown flag '$arg'" >&2
      exit 1
      ;;
  esac
done

if [[ -d "$HOME/.blood/bin" ]]; then
  export PATH="$HOME/.blood/bin:$PATH"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

EVAL_BIN="${BLOODY_NIX_EVAL:-$TMP_DIR/bloody-nix-eval}"
HASH_BIN="${BLOODY_NIX_HASH:-$TMP_DIR/bloody-nix-hash}"
STORE_BIN="${BLOODY_NIX_STORE:-$TMP_DIR/bloody-nix-store}"

if [[ ! -x "$EVAL_BIN" ]]; then
  blood build bloody_nix_eval.main --release -o "$EVAL_BIN"
fi
if [[ ! -x "$HASH_BIN" ]]; then
  blood build bloody_nix_hash.main --release -o "$HASH_BIN"
fi
if [[ ! -x "$STORE_BIN" ]]; then
  blood build bloody_nix_store.main --release -o "$STORE_BIN"
fi

HAS_NIX=0
if command -v nix >/dev/null 2>&1; then
  HAS_NIX=1
fi

pass_count=0

echo "==> golden & differential eval tests (tests/eval/)"
for f in tests/eval/*.nix; do
  base="${f%.nix}"
  expr="$(cat "$f")"

  if [[ -f "${base}.err" ]]; then
    expected_err="$(cat "${base}.err")"
    if actual_out="$("$EVAL_BIN" --expr "$expr" 2>"$TMP_DIR/stderr")"; then
      echo "FAIL (expected error): $f (stdout='$actual_out')" >&2
      exit 1
    fi
    actual_err="$(cat "$TMP_DIR/stderr")"
    if [[ "$actual_err" != "$expected_err" ]]; then
      echo "FAIL (diagnostic mismatch): $f" >&2
      diff -u <(printf '%s\n' "$expected_err") <(printf '%s\n' "$actual_err") || true
      exit 1
    fi
    pass_count=$((pass_count + 1))
    continue
  fi

  if [[ -f "${base}.out" ]]; then
    expected_out="$(cat "${base}.out")"
    actual_out="$("$EVAL_BIN" --expr "$expr")"
    if [[ "$actual_out" != "$expected_out" ]]; then
      echo "FAIL (golden .out mismatch): $f" >&2
      diff -u <(printf '%s\n' "$expected_out") <(printf '%s\n' "$actual_out") || true
      exit 1
    fi
    if [[ "$HAS_NIX" -eq 1 ]]; then
      nix_out="$(nix eval --expr "$expr")"
      if [[ "$actual_out" != "$nix_out" ]]; then
        echo "FAIL (differential vs nix eval): $f" >&2
        diff -u <(printf '%s\n' "$nix_out") <(printf '%s\n' "$actual_out") || true
        exit 1
      fi
    fi
    pass_count=$((pass_count + 1))
  fi

  if [[ -f "${base}.json" ]]; then
    expected_json="$(cat "${base}.json")"
    actual_json="$("$EVAL_BIN" --json --expr "$expr")"
    if [[ "$actual_json" != "$expected_json" ]]; then
      echo "FAIL (golden .json mismatch): $f" >&2
      diff -u <(printf '%s\n' "$expected_json") <(printf '%s\n' "$actual_json") || true
      exit 1
    fi
    if [[ "$HAS_NIX" -eq 1 ]]; then
      nix_json="$(nix eval --json --expr "$expr")"
      if [[ "$actual_json" != "$nix_json" ]]; then
        echo "FAIL (differential vs nix eval --json): $f" >&2
        diff -u <(printf '%s\n' "$nix_json") <(printf '%s\n' "$actual_json") || true
        exit 1
      fi
    fi
    pass_count=$((pass_count + 1))
  fi
done

echo "==> negative lexer span tests (tests/parse/)"
for f in tests/parse/err_*.nix; do
  base="${f%.nix}"
  expr="$(cat "$f")"
  expected_err="$(cat "${base}.err")"
  if "$EVAL_BIN" --expr "$expr" >/dev/null 2>"$TMP_DIR/stderr"; then
    echo "FAIL (expected lex/parse error): $f" >&2
    exit 1
  fi
  actual_err="$(cat "$TMP_DIR/stderr")"
  if [[ "$actual_err" != "$expected_err" ]]; then
    echo "FAIL (span diagnostic mismatch): $f" >&2
    diff -u <(printf '%s\n' "$expected_err") <(printf '%s\n' "$actual_err") || true
    exit 1
  fi
  pass_count=$((pass_count + 1))
done

echo "==> store fixtures & hash differential checks (tests/store/)"
test -s tests/store/bloody-test.drv
test -s tests/store/bloody-test.expected-path
if [[ "$HAS_NIX" -eq 1 ]]; then
  for algo in md5 sha1 sha256 sha512 blake3; do
    ours="$("$HASH_BIN" file --type "$algo" --sri tests/store/bloody-test.drv)"
    theirs="$(nix --extra-experimental-features blake3-hashes hash file --type "$algo" --sri tests/store/bloody-test.drv)"
    if [[ "$ours" != "$theirs" ]]; then
      echo "FAIL (hash differential $algo): ours=$ours nix=$theirs" >&2
      exit 1
    fi
    pass_count=$((pass_count + 1))
  done

  echo "==> tests/lib/*.nix parse/eval validation via nix 2.35.6"
  for lf in tests/lib/*.nix; do
    nix eval --impure --expr "let x = import $ROOT/$lf; in builtins.length (builtins.attrNames x)" >/dev/null
    pass_count=$((pass_count + 1))
  done

  if [[ -d tests/lang ]]; then
    echo "==> tests/lang/ differential matrix & nix-instantiate --parse checks"
    for lf in tests/lang/*.nix; do
      nix-instantiate --parse "$lf" >/dev/null
      ours="$("$EVAL_BIN" --file "$lf")"
      theirs="$(nix eval --file "$lf")"
      if [[ "$ours" != "$theirs" ]]; then
        echo "FAIL (tests/lang differential): $lf" >&2
        diff -u <(printf '%s\n' "$theirs") <(printf '%s\n' "$ours") || true
        exit 1
      fi
      pass_count=$((pass_count + 1))
    done
  fi
else
  echo "note: nix not found on PATH; skipping differential nix comparisons"
fi

if [[ "$RUN_FUZZ" -eq 1 ]]; then
  echo "==> fuzz lane (blood test --engine vm -k 'fuzz:')"
  blood test --engine vm -k "fuzz:"
fi

echo "==> end-to-end CLI integration tests (tests/integration/run.sh)"
BLOODY_NIX_EVAL="$EVAL_BIN" BLOODY_NIX_HASH="$HASH_BIN" BLOODY_NIX_STORE="$STORE_BIN" ./tests/integration/run.sh

echo "==> adversarial CLI & daemon security tests (tests/integration/adversarial.sh)"
BLOODY_NIX_STORE="$STORE_BIN" ./tests/integration/adversarial.sh

echo "==> differential coreutils vs GNU + grammar fuzzing (parallel)"
BLOODY_COREUTILS="${BLOODY_COREUTILS:-}" ./tests/coreutils/run.sh >"$TMP_DIR/coreutils.log" 2>&1 &
cu_pid=$!
python3 ./scripts/diff_fuzz.py --eval-bin "$EVAL_BIN" --count 300 --seed 20261225 >"$TMP_DIR/diff_fuzz.log" 2>&1 &
df_pid=$!

cu_rc=0
wait "$cu_pid" || cu_rc=$?
df_rc=0
wait "$df_pid" || df_rc=$?

echo "==> differential coreutils vs GNU suite (tests/coreutils/run.sh)"
cat "$TMP_DIR/coreutils.log"
echo "==> differential grammar fuzzing (scripts/diff_fuzz.py)"
cat "$TMP_DIR/diff_fuzz.log"
if [[ "$cu_rc" -ne 0 || "$df_rc" -ne 0 ]]; then
  exit 1
fi

echo "ok: test_suite passed ($pass_count golden/store/lib checks + integration + diff fuzz, differential nix=$HAS_NIX)"
