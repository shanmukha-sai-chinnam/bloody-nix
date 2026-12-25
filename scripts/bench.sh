#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ -d "$HOME/.blood/bin" ]]; then
  export PATH="$HOME/.blood/bin:$PATH"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

measure_cmd() {
  local label="$1"
  shift
  python3 - "$label" "$@" <<'PY'
import resource, subprocess, sys, time
label = sys.argv[1]
cmd = sys.argv[2:]
t0 = time.perf_counter()
proc = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
dt_ms = (time.perf_counter() - t0) * 1000.0
rss_kb = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
print(f"{label:34s} {dt_ms:8.1f} ms   peak_rss={rss_kb} KB")
PY
}

echo "==> bloody-nix benchmark & memory snapshot"
blood --version
measure_cmd "build bloody-nix-hash (--release)" blood build bloody_nix_hash.main --release -o "$TMP_DIR/bloody-nix-hash"
measure_cmd "build bloody-nix-eval (--release)" blood build bloody_nix_eval.main --release -o "$TMP_DIR/bloody-nix-eval"

ls -lh "$TMP_DIR/bloody-nix-hash" "$TMP_DIR/bloody-nix-eval"

python3 - "$TMP_DIR/bloody-nix-eval" "$TMP_DIR/bloody-nix-hash" <<'PY'
import os, subprocess, sys, time
eval_bin, hash_bin = sys.argv[1], sys.argv[2]
expr = 'let x = 2; y = 3; in { sum = x + y * 4; ok = x < y && !(false); list = [ 1 2 ] ++ [ 3 ]; }'
t0 = time.perf_counter()
for _ in range(100):
    subprocess.run([eval_bin, "--json", "--expr", expr], stdout=subprocess.DEVNULL, check=True)
dt = (time.perf_counter() - t0) * 1000.0
print(f"{'100x bloody-nix-eval --json':34s} {dt:8.1f} ms   ({dt/100:.2f} ms/call)")

t0 = time.perf_counter()
for _ in range(100):
    subprocess.run([hash_bin, "file", "--type", "blake3", "--sri", "tests/store/bloody-test.drv"], stdout=subprocess.DEVNULL, check=True)
dt = (time.perf_counter() - t0) * 1000.0
print(f"{'100x bloody-nix-hash blake3':34s} {dt:8.1f} ms   ({dt/100:.2f} ms/call)")
PY
