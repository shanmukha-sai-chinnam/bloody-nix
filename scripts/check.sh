#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

RUN_SANITIZERS=0
for arg in "$@"; do
  case "$arg" in
    --sanitizers) RUN_SANITIZERS=1 ;;
    --help|-h)
      echo "usage: ./scripts/check.sh [--sanitizers]"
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

if [[ "$RUN_SANITIZERS" -eq 1 ]]; then
  echo "==> blood test --engine native --release --guard"
  blood test --engine native --release --guard
  echo "==> blood test --engine native --release --ubsan"
  blood test --engine native --release --ubsan
  echo "==> blood test --engine native --release --asan"
  blood test --engine native --release --asan
fi

echo "==> bloody-nix-hash CLI build & smoke test"
TMP_CLI="$(mktemp -d)"
trap 'rm -rf "$TMP_CLI"' EXIT
blood build bloody_nix_hash.main --release -o "$TMP_CLI/bloody-nix-hash"
printf 'abc' > "$TMP_CLI/abc.txt"
"$TMP_CLI/bloody-nix-hash" --version >/dev/null
got_s256="$("$TMP_CLI/bloody-nix-hash" file --type sha256 --sri "$TMP_CLI/abc.txt")"
test "$got_s256" = "sha256-ungWv48Bz+pBQUDeXa4iI7ADYaOWF3qctBD/YfIAFa0="
got_b3="$("$TMP_CLI/bloody-nix-hash" file --type blake3 --sri "$TMP_CLI/abc.txt")"
test "$got_b3" = "blake3-ZDezrDhGUTP/tjt1JzqNtUjFWEZdedsD/TWcbNW9nYU="
got_conv="$("$TMP_CLI/bloody-nix-hash" convert --from sri --to base32 "$got_s256")"
test "$got_conv" = "1b8m03r63zqhnjf7l5wnldhh7c134ap5vpj0850ymkq1iyzicy5s"
! "$TMP_CLI/bloody-nix-hash" path --type sha256 /dev/null 2>/dev/null
! "$TMP_CLI/bloody-nix-hash" bogus 2>/dev/null

echo "==> bloody-nix-eval CLI build & smoke test"
blood build bloody_nix_eval.main --release -o "$TMP_CLI/bloody-nix-eval"
test "$("$TMP_CLI/bloody-nix-eval" --expr 'let x = 2; in { a = x + 3; b = [ 1 ] ++ [ 2 ]; }')" = "{ a = 5; b = [ 1 2 ]; }"
test "$("$TMP_CLI/bloody-nix-eval" --json --expr 'let x = 2; in { a = x + 3; b = [ 1 ] ++ [ 2 ]; }')" = '{"a":5,"b":[1,2]}'
! "$TMP_CLI/bloody-nix-eval" --expr '1 / 0' 2>/dev/null

echo "==> bloody-nix-store CLI build & smoke test"
blood build bloody_nix_store.main --release -o "$TMP_CLI/bloody-nix-store"
"$TMP_CLI/bloody-nix-store" --version >/dev/null
"$TMP_CLI/bloody-nix-store" --help >/dev/null
! "$TMP_CLI/bloody-nix-store" bogus 2>/dev/null

echo "==> golden, negative-span, and differential test suite"
BLOODY_NIX_EVAL="$TMP_CLI/bloody-nix-eval" BLOODY_NIX_HASH="$TMP_CLI/bloody-nix-hash" BLOODY_NIX_STORE="$TMP_CLI/bloody-nix-store" ./scripts/test_suite.sh

echo "==> docs & asset checks"
if command -v python3 >/dev/null 2>&1; then
  MOD_COUNT="$(ls crates/nix-util/*.blood | grep -v '_tests\.blood$' | grep -v -E '^crates/nix-util/(lib|package)\.blood$' | wc -l | tr -d ' ')"
  python3 - "$MOD_COUNT" <<'PY'
import re, sys, xml.etree.ElementTree as ET
mod_count = sys.argv[1]
ET.parse("docs/assets/bloody-nix-logo.svg")
readme = open("README.md").read()
security = open("SECURITY.md").read()
html = open("docs/index.html").read()
assert f"{mod_count} modules" in readme, f"README.md missing '{mod_count} modules'"
assert f"(`{mod_count}` modules)" in security, f"SECURITY.md missing '(`{mod_count}` modules)'"
assert f"<strong>{mod_count}</strong><span>Modules Ported</span>" in html, f"docs/index.html drawer missing module count {mod_count}"
assert f"<b>{mod_count}</b> modules" in html, f"docs/index.html badge missing module count {mod_count}"
scripts = re.findall(r"<script[^>]*>(.*?)</script>", html, re.S)
assert scripts, "docs/index.html missing inline script"
print(f"docs ok: {mod_count} modules, SVG valid, {len(scripts)} script block(s)")
PY
  if command -v node >/dev/null 2>&1; then
    python3 -c 'import re; html=open("docs/index.html").read(); open("/tmp/bnix_ci_pages.js","w").write("\n".join(re.findall(r"<script[^>]*>(.*?)</script>", html, re.S)))'
    node --check /tmp/bnix_ci_pages.js
    rm -f /tmp/bnix_ci_pages.js
    echo "inline JS ok"
  fi
fi

echo "==> coverage & smell audit"
./scripts/coverage_audit.sh

echo "ok: all checks passed"
