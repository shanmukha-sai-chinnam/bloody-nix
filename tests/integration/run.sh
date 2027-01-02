#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

if [[ -d "$HOME/.blood/bin" ]]; then
  export PATH="$HOME/.blood/bin:$PATH"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

EVAL_BIN="${BLOODY_NIX_EVAL:-$TMP_DIR/bloody-nix-eval}"
HASH_BIN="${BLOODY_NIX_HASH:-$TMP_DIR/bloody-nix-hash}"

if [[ ! -x "$EVAL_BIN" ]]; then
  blood build bloody_nix_eval.main --release -o "$EVAL_BIN"
fi
if [[ ! -x "$HASH_BIN" ]]; then
  blood build bloody_nix_hash.main --release -o "$HASH_BIN"
fi

HAS_NIX=0
if command -v nix >/dev/null 2>&1; then
  HAS_NIX=1
fi

checks=0
ok() { checks=$((checks + 1)); }
fail() { echo "INTEGRATION FAIL: $*" >&2; exit 1; }

expect_fail() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>"$TMP_DIR/err"; then
    fail "$label (expected non-zero exit)"
  fi
  test -s "$TMP_DIR/err" || fail "$label (expected stderr diagnostic)"
  ok
}

echo "==> integration: bloody-nix-hash CLI"
"$HASH_BIN" --version >/dev/null; ok
"$HASH_BIN" --help >/dev/null; ok

# Chunk-boundary fixture files (0, 1, 1024, 1025, 65536, 100000 bytes)
mkdir -p "$TMP_DIR/files" "$TMP_DIR/tree/sub dir" "$TMP_DIR/empty_dir"
: > "$TMP_DIR/files/sz_0"
printf 'x' > "$TMP_DIR/files/sz_1"
head -c 1024 /dev/zero | tr '\0' 'A' > "$TMP_DIR/files/sz_1024"
head -c 1025 /dev/zero | tr '\0' 'B' > "$TMP_DIR/files/sz_1025"
head -c 65536 /dev/zero | tr '\0' 'C' > "$TMP_DIR/files/sz_65536"
head -c 100000 /dev/zero | tr '\0' 'D' > "$TMP_DIR/files/sz_100000"
printf '\x00\x01\xfe\xffhello' > "$TMP_DIR/files/binary.bin"

# Complex NAR tree: regular file, exec script, file with spaces, symlink, dangling symlink, subdir
printf '#!/bin/sh\necho ok\n' > "$TMP_DIR/tree/run.sh"
chmod +x "$TMP_DIR/tree/run.sh"
printf 'space content\n' > "$TMP_DIR/tree/sub dir/hello world.txt"
ln -s "run.sh" "$TMP_DIR/tree/link-to-exec"
ln -s "nonexistent-target" "$TMP_DIR/tree/dangling-link"

for algo in md5 sha1 sha256 sha512 blake3; do
  # convert round-trip matrix: sri -> base16 -> nix32 -> base64 -> sri
  sri="$("$HASH_BIN" file --type "$algo" --sri "$TMP_DIR/files/sz_1025")"
  b16="$("$HASH_BIN" convert --from sri --to base16 "$sri")"
  n32="$("$HASH_BIN" convert --hash-algo "$algo" --from base16 --to nix32 "$b16")"
  b64="$("$HASH_BIN" convert --hash-algo "$algo" --from nix32 --to base64 "$n32")"
  back="$("$HASH_BIN" convert --hash-algo "$algo" --from base64 --to sri "$b64")"
  [[ "$back" == "$sri" ]] || fail "convert round-trip failed for $algo: $sri vs $back"
  ok

  if [[ "$HAS_NIX" -eq 1 ]]; then
    for sz in sz_0 sz_1 sz_1024 sz_1025 sz_65536 sz_100000 binary.bin; do
      ours="$("$HASH_BIN" file --type "$algo" --sri "$TMP_DIR/files/$sz")"
      theirs="$(nix --extra-experimental-features blake3-hashes hash file --type "$algo" --sri "$TMP_DIR/files/$sz")"
      [[ "$ours" == "$theirs" ]] || fail "hash file $algo $sz: ours=$ours nix=$theirs"
      ok
    done
    for p in "$TMP_DIR/empty_dir" "$TMP_DIR/tree" "$TMP_DIR/tree/run.sh" "$TMP_DIR/tree/dangling-link" "$TMP_DIR/tree/link-to-exec"; do
      ours="$("$HASH_BIN" path --type "$algo" --sri "$p")"
      theirs="$(nix --extra-experimental-features blake3-hashes hash path --type "$algo" --sri "$p")"
      [[ "$ours" == "$theirs" ]] || fail "hash path $algo $p: ours=$ours nix=$theirs"
      ok
    done
  fi
done

# Adversarial hash CLI cases
expect_fail "hash /dev/null rejected" "$HASH_BIN" path --type sha256 /dev/null
expect_fail "hash missing file" "$HASH_BIN" file --type sha256 "$TMP_DIR/does-not-exist"
expect_fail "hash unknown subcommand" "$HASH_BIN" bogus
expect_fail "hash dangling --type" "$HASH_BIN" file --type
expect_fail "hash dangling --to" "$HASH_BIN" convert --from sri --to
expect_fail "hash algo mismatch" "$HASH_BIN" convert --hash-algo sha1 --from sri --to base16 "sha256-ungWv48Bz+pBQUDeXa4iI7ADYaOWF3qctBD/YfIAFa0="
expect_fail "hash extra positional arg" "$HASH_BIN" file --type sha256 "$TMP_DIR/files/sz_0" "$TMP_DIR/files/sz_1"
expect_fail "hash unknown algo" "$HASH_BIN" file --type sha999 "$TMP_DIR/files/sz_0"

echo "==> integration: bloody-nix-eval CLI"
"$EVAL_BIN" --version >/dev/null; ok
"$EVAL_BIN" --help >/dev/null; ok

# Flag order independence
out1="$("$EVAL_BIN" --json --expr '{ a = 1; b = [ 2 3 ]; }')"
out2="$("$EVAL_BIN" --expr '{ a = 1; b = [ 2 3 ]; }' --json)"
[[ "$out1" == '{"a":1,"b":[2,3]}' && "$out1" == "$out2" ]] || fail "eval --json flag ordering mismatch"
ok

# Deep nesting fails cleanly with DepthExceeded (no crash)
deep="$(python3 -c 'print("(" * 200 + "1" + ")" * 200)')"
expect_fail "eval depth limit" "$EVAL_BIN" --expr "$deep"

# Adversarial eval CLI cases
expect_fail "eval no args" "$EVAL_BIN"
expect_fail "eval missing --expr arg" "$EVAL_BIN" --expr
expect_fail "eval missing --file arg" "$EVAL_BIN" --file
expect_fail "eval missing file path" "$EVAL_BIN" --file "$TMP_DIR/nope.nix"
expect_fail "eval unknown flag" "$EVAL_BIN" --nope '1'
expect_fail "eval i64::MIN / -1 overflow" "$EVAL_BIN" --expr '(-9223372036854775807 - 1) / (-1)'

# --file evaluation of all 3 pure-Nix tests/lib/*.nix libraries natively
for lf in tests/lib/trivial.nix tests/lib/lists.nix tests/lib/attrsets.nix; do
  "$EVAL_BIN" --file "$lf" >/dev/null
  ok
done

# End-to-end call into tests/lib/attrsets.nix filterAttrs + hasAttrByPath
attrsets_src="$(cat tests/lib/attrsets.nix)"
got_filt="$("$EVAL_BIN" --json --expr "let a = $attrsets_src; in a.filterAttrs (n: v: v > 1) { a = 1; b = 2; c = 3; }")"
[[ "$got_filt" == '{"b":2,"c":3}' ]] || fail "lib/attrsets.nix filterAttrs mismatch: $got_filt"
ok

if [[ -n "${BLOODY_NIX_STORE:-}" && -x "$BLOODY_NIX_STORE" ]]; then
  echo "==> integration: bloody-nix-store CLI"
  "$BLOODY_NIX_STORE" --version | grep -q "bloody-nix-store" || fail "store --version"
  ok
  "$BLOODY_NIX_STORE" --help | grep -q "path-info" || fail "store --help"
  ok
  expect_fail "store unknown cmd" "$BLOODY_NIX_STORE" bogus
  expect_fail "store no args" "$BLOODY_NIX_STORE"
  expect_fail "store is-valid missing arg" "$BLOODY_NIX_STORE" is-valid
  expect_fail "store path-info missing arg" "$BLOODY_NIX_STORE" path-info

  if [[ -S /nix/var/nix/daemon-socket/socket && "$HAS_NIX" -eq 1 ]]; then
    ping_out="$("$BLOODY_NIX_STORE" ping)"
    echo "$ping_out" | grep -q "Protocol: 1\." || fail "store ping protocol mismatch: $ping_out"
    ok
    if missing_out="$("$BLOODY_NIX_STORE" is-valid /nix/store/00000000000000000000000000000000-bloody-missing)"; then
      fail "store is-valid missing should exit non-zero"
    fi
    [[ "$missing_out" == "false" ]] || fail "store is-valid missing stdout mismatch: $missing_out"
    ok
    expect_fail "store path-info missing" "$BLOODY_NIX_STORE" path-info /nix/store/00000000000000000000000000000000-bloody-missing
    real_path="$(command -v nix | xargs readlink -f | sed 's|\(/nix/store/[^/]*\).*|\1|')"
    "$BLOODY_NIX_STORE" is-valid "$real_path" | grep -qx "true" || fail "store is-valid real failed"
    ok
    ours_json="$("$BLOODY_NIX_STORE" path-info --json "$real_path")"
    theirs_json="$(nix path-info --json --json-format 1 "$real_path")"
    python3 - "$real_path" "$ours_json" "$theirs_json" <<'PY'
import json, sys
p, ours, theirs_map = sys.argv[1], json.loads(sys.argv[2]), json.loads(sys.argv[3])
theirs = theirs_map[p]
for k in ("ca", "deriver", "narHash", "narSize", "references", "registrationTime", "signatures", "ultimate"):
    if ours[k] != theirs[k]:
        raise SystemExit(f"path-info mismatch on {k}: ours={ours[k]!r} nix={theirs[k]!r}")
PY
    ok
    qvp_out="$("$BLOODY_NIX_STORE" query-valid-paths /nix/store/00000000000000000000000000000000-bloody-missing "$real_path")"
    [[ "$qvp_out" == "$real_path" ]] || fail "store query-valid-paths mismatch: $qvp_out"
    ok
    nh_ours="$("$BLOODY_NIX_STORE" nar-hash --type sha256 "$real_path")"
    nh_theirs="$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(next(iter(d.values()))["narHash"])' "$theirs_json")"
    [[ "$nh_ours" == "$nh_theirs" ]] || fail "store nar-hash mismatch: ours=$nh_ours nix=$nh_theirs"
    ok
    expect_fail "store nar-hash missing" "$BLOODY_NIX_STORE" nar-hash --type sha256 /nix/store/00000000000000000000000000000000-bloody-missing
    expect_fail "store query-valid-paths no args" "$BLOODY_NIX_STORE" query-valid-paths
    expect_fail "store nar-hash bad algo" "$BLOODY_NIX_STORE" nar-hash --type nope "$real_path"
  fi
  # Live Blood-native daemon loopback check (both bloody-nix-store & nix 2.35.6).
  bd_sock="$TMP_DIR/bloody-daemon.sock"
  bd_db="$TMP_DIR/bloody-daemon.sqlite"
  "$BLOODY_NIX_STORE" daemon --socket "$bd_sock" --db "$bd_db" --max-clients 1 >/dev/null 2>&1 &
  bd_pid=$!
  for _ in $(seq 1 40); do [[ -S "$bd_sock" ]] && break; sleep 0.05; done
  bd_ping="$(NIX_DAEMON_SOCKET_PATH="$bd_sock" "$BLOODY_NIX_STORE" ping)"
  wait "$bd_pid"
  BNIX_VER="$(sed -n 's/^pub const BLOODY_NIX_VERSION: str = "\([^"]*\)".*/\1/p' "$ROOT/crates/nix-util/version.blood")"
  echo "$bd_ping" | grep -q "Version: bloody-nix-${BNIX_VER}" || fail "bloody daemon ping failed: $bd_ping"
  ok
  if [[ "$HAS_NIX" -eq 1 ]]; then
    bd_sock2="$TMP_DIR/bloody-daemon2.sock"
    "$BLOODY_NIX_STORE" daemon --socket "$bd_sock2" --db "$bd_db" --max-clients 1 >/dev/null 2>&1 &
    bd_pid2=$!
    for _ in $(seq 1 40); do [[ -S "$bd_sock2" ]] && break; sleep 0.05; done
    nix_info="$(nix store info --store "unix://$bd_sock2" 2>&1)"
    wait "$bd_pid2"
    echo "$nix_info" | grep -q "Version: bloody-nix-${BNIX_VER}" || fail "nix store info vs bloody daemon failed: $nix_info"
    ok
  fi

  # Permanent E2E checks: fetch-archive + build (M1/M2/Wave L)
  arch_src="$TMP_DIR/arch-src"
  arch_dst="$TMP_DIR/arch-dst"
  arch_tgz="$TMP_DIR/sample.tar.gz"
  mkdir -p "$arch_src/pkg"
  printf 'hello-arch\n' > "$arch_src/pkg/hi.txt"
  tar -czf "$arch_tgz" -C "$arch_src" pkg
  "$BLOODY_NIX_STORE" fetch-archive --strip-root "$arch_tgz" "$arch_dst" >/dev/null
  [[ "$(cat "$arch_dst/hi.txt")" == "hello-arch" ]] || fail "fetch-archive content mismatch"
  ok

  bld_store="$TMP_DIR/bld-store"
  bld_db="$TMP_DIR/bld.sqlite"
  bld_nix="$TMP_DIR/hello.nix"
  cat > "$bld_nix" <<'EOF'
derivation {
  name = "hello-e2e";
  system = "x86_64-linux";
  builder = "/bin/sh";
  args = [ "-c" "echo bloody-e2e > $out" ];
}
EOF
  bld_out="$("$BLOODY_NIX_STORE" build --store "$bld_store" --db "$bld_db" --no-sandbox "$bld_nix")"
  [[ "$(cat "$bld_out")" == "bloody-e2e" ]] || fail "bloody-nix-store build mismatch: $bld_out"
  ok
fi

echo "ok: integration suite passed ($checks checks, differential nix=$HAS_NIX)"
