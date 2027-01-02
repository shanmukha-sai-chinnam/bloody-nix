#!/usr/bin/env bash
set -euo pipefail

# Adversarial CLI & security test suite for bloody-nix-store surfaces:
#   - fetch-archive: zip-slip, absolute path, symlink escape, truncated archives, bad SRI hash
#   - fetch-git: missing rev, bad SRI hash, symlink escape / invalid repo (no partial dest write)
#   - build: failing builder, mutual .drv cycle, missing input_src, missing input_drv
#   - daemon: truncated frames, oversized collection counts, invalid hash part / SQL special chars
#
# Usage: [BLOODY_NIX_STORE=/path/to/bloody-nix-store] ./tests/integration/adversarial.sh

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

if [[ -d "$HOME/.blood/bin" ]]; then
  export PATH="$HOME/.blood/bin:$PATH"
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/bnix-adv-XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

STORE_BIN="${BLOODY_NIX_STORE:-$TMP_DIR/bloody-nix-store}"
if [[ ! -x "$STORE_BIN" ]]; then
  blood build bloody_nix_store.main --release -o "$STORE_BIN" >/dev/null
fi

checks=0
ok() { checks=$((checks + 1)); }
fail() { echo "ADVERSARIAL FAIL: $*" >&2; exit 1; }

expect_fail_no_dest() {
  local label="$1"
  local dest="$2"
  shift 2
  if "$@" >/dev/null 2>"$TMP_DIR/err"; then
    fail "$label (expected non-zero exit)"
  fi
  test -s "$TMP_DIR/err" || fail "$label (expected stderr diagnostic)"
  test ! -e "$dest" || fail "$label (partial destination '$dest' left behind)"
  ok
}

echo "==> adversarial: fetch-archive"
# Build crafted malicious tar/zip archives via Python stdlib (no host escape).
python3 - "$TMP_DIR" <<'PY'
import io, os, stat, tarfile, zipfile, sys
td = sys.argv[1]

# 1. Tar path traversal (../escape)
with tarfile.open(os.path.join(td, "slip.tar.gz"), "w:gz") as tf:
    data = b"pwn"
    ti = tarfile.TarInfo("../escape.txt")
    ti.size = len(data)
    tf.addfile(ti, io.BytesIO(data))

# 2. Tar absolute path
with tarfile.open(os.path.join(td, "abs.tar.gz"), "w:gz") as tf:
    data = b"pwn"
    ti = tarfile.TarInfo("/tmp/bnix-abs-escape")
    ti.size = len(data)
    tf.addfile(ti, io.BytesIO(data))

# 3. Zip path traversal (../escape)
with zipfile.ZipFile(os.path.join(td, "slip.zip"), "w") as zf:
    zf.writestr("../escape.txt", b"pwn")

# 4. Zip symlink write-through escape (symlink followed by child write)
with zipfile.ZipFile(os.path.join(td, "sym.zip"), "w") as zf:
    zi = zipfile.ZipInfo("pkg/badlink")
    zi.create_system = 3
    zi.external_attr = (stat.S_IFLNK | 0o777) << 16
    zf.writestr(zi, td.encode("utf-8"))
    zf.writestr("pkg/badlink/pwned.txt", b"pwn")

# 5. Truncated gzip tar
with open(os.path.join(td, "trunc.tar.gz"), "wb") as fh:
    fh.write(b"\x1f\x8b\x08\x00\x00\x00\x00\x00\x00\x03abc")

# 6. Truncated zip
with open(os.path.join(td, "trunc.zip"), "wb") as fh:
    fh.write(b"PK\x03\x04\x14\x00\x00\x00")

# 7. Benign tar.gz for hash-mismatch test
with tarfile.open(os.path.join(td, "good.tar.gz"), "w:gz") as tf:
    data = b"ok\n"
    ti = tarfile.TarInfo("pkg/ok.txt")
    ti.size = len(data)
    tf.addfile(ti, io.BytesIO(data))
PY

expect_fail_no_dest "tar ../ traversal" "$TMP_DIR/out-slip-tar" \
  "$STORE_BIN" fetch-archive "$TMP_DIR/slip.tar.gz" "$TMP_DIR/out-slip-tar"
expect_fail_no_dest "tar absolute path" "$TMP_DIR/out-abs-tar" \
  "$STORE_BIN" fetch-archive "$TMP_DIR/abs.tar.gz" "$TMP_DIR/out-abs-tar"
expect_fail_no_dest "zip ../ traversal" "$TMP_DIR/out-slip-zip" \
  "$STORE_BIN" fetch-archive "$TMP_DIR/slip.zip" "$TMP_DIR/out-slip-zip"
expect_fail_no_dest "zip symlink write-through escape" "$TMP_DIR/out-sym-zip" \
  "$STORE_BIN" fetch-archive --strip-root "$TMP_DIR/sym.zip" "$TMP_DIR/out-sym-zip"
test ! -e "$TMP_DIR/pwned.txt" || fail "zip symlink write-through created pwned.txt"
expect_fail_no_dest "truncated tar.gz" "$TMP_DIR/out-trunc-tar" \
  "$STORE_BIN" fetch-archive "$TMP_DIR/trunc.tar.gz" "$TMP_DIR/out-trunc-tar"
expect_fail_no_dest "truncated zip" "$TMP_DIR/out-trunc-zip" \
  "$STORE_BIN" fetch-archive "$TMP_DIR/trunc.zip" "$TMP_DIR/out-trunc-zip"
expect_fail_no_dest "mismatched SRI narHash" "$TMP_DIR/out-bad-sri" \
  "$STORE_BIN" fetch-archive --strip-root \
  --nar-hash "sha256-0000000000000000000000000000000000000000000=" \
  "$TMP_DIR/good.tar.gz" "$TMP_DIR/out-bad-sri"
test ! -e "$TMP_DIR/escape.txt" || fail "tar/zip traversal wrote parent file"
test ! -e "/tmp/bnix-abs-escape" || fail "tar absolute path wrote /tmp/bnix-abs-escape"
ok

echo "==> adversarial: fetch-git"
mkdir -p "$TMP_DIR/not-a-repo"
expect_fail_no_dest "fetch-git non-repo" "$TMP_DIR/out-git-bad" \
  "$STORE_BIN" fetch-git "$TMP_DIR/not-a-repo" "$TMP_DIR/out-git-bad"
if command -v git >/dev/null 2>&1; then
  REPO="$TMP_DIR/repo"
  mkdir -p "$REPO"
  git -C "$REPO" init -q
  git -C "$REPO" config user.name test
  git -C "$REPO" config user.email test@example.invalid
  printf 'hello\n' > "$REPO/hi.txt"
  git -C "$REPO" add hi.txt
  git -C "$REPO" commit -q -m init
  expect_fail_no_dest "fetch-git nonexistent rev" "$TMP_DIR/out-git-rev" \
    "$STORE_BIN" fetch-git --rev "0000000000000000000000000000000000000000" "$REPO" "$TMP_DIR/out-git-rev"
  expect_fail_no_dest "fetch-git bad SRI narHash" "$TMP_DIR/out-git-sri" \
    "$STORE_BIN" fetch-git \
    --nar-hash "sha256-0000000000000000000000000000000000000000000=" \
    "$REPO" "$TMP_DIR/out-git-sri"
fi

echo "==> adversarial: build"
BSTORE="$TMP_DIR/bstore"
BDB="$TMP_DIR/b.sqlite"
cat > "$TMP_DIR/fail.nix" <<'EOF'
derivation {
  name = "adv-fail";
  system = "x86_64-linux";
  builder = "/bin/sh";
  args = [ "-c" "exit 42" ];
}
EOF
if "$STORE_BIN" build --store "$BSTORE" --db "$BDB" --no-sandbox "$TMP_DIR/fail.nix" >/dev/null 2>"$TMP_DIR/err"; then
  fail "failing builder unexpectedly succeeded"
fi
test -s "$TMP_DIR/err" || fail "failing builder missing stderr"
ok

# Mutual .drv cycle
A_DRV="$TMP_DIR/a.drv"
B_DRV="$TMP_DIR/b.drv"
printf 'Derive([("out","/nix/store/0000000000000000000000000000000a-a","","")],[("%s",["out"])],[],"x86_64-linux","/bin/sh",["-c","true"],[("out","/nix/store/0000000000000000000000000000000a-a")])' "$B_DRV" > "$A_DRV"
printf 'Derive([("out","/nix/store/0000000000000000000000000000000b-b","","")],[("%s",["out"])],[],"x86_64-linux","/bin/sh",["-c","true"],[("out","/nix/store/0000000000000000000000000000000b-b")])' "$A_DRV" > "$B_DRV"
if "$STORE_BIN" build --store "$BSTORE" --db "$BDB" --no-sandbox "$A_DRV" >/dev/null 2>"$TMP_DIR/err"; then
  fail "mutual .drv cycle unexpectedly succeeded"
fi
test -s "$TMP_DIR/err" || fail "mutual .drv cycle missing stderr"
ok

# Missing input_src
MISS_SRC_DRV="$TMP_DIR/miss-src.drv"
printf 'Derive([("out","/nix/store/0000000000000000000000000000000c-c","","")],[],["/nix/store/00000000000000000000000000000000-missing-src"],"x86_64-linux","/bin/sh",["-c","true"],[("out","/nix/store/0000000000000000000000000000000c-c")])' > "$MISS_SRC_DRV"
if "$STORE_BIN" build --store "$BSTORE" --db "$BDB" --no-sandbox "$MISS_SRC_DRV" >/dev/null 2>"$TMP_DIR/err"; then
  fail "missing input_src unexpectedly succeeded"
fi
test -s "$TMP_DIR/err" || fail "missing input_src missing stderr"
ok

# Missing input_drv
MISS_DRV="$TMP_DIR/miss-drv.drv"
printf 'Derive([("out","/nix/store/0000000000000000000000000000000d-d","","")],[("/tmp/does-not-exist-adv.drv",["out"])],[],"x86_64-linux","/bin/sh",["-c","true"],[("out","/nix/store/0000000000000000000000000000000d-d")])' > "$MISS_DRV"
if "$STORE_BIN" build --store "$BSTORE" --db "$BDB" --no-sandbox "$MISS_DRV" >/dev/null 2>"$TMP_DIR/err"; then
  fail "missing input_drv unexpectedly succeeded"
fi
test -s "$TMP_DIR/err" || fail "missing input_drv missing stderr"
ok

echo "==> adversarial: daemon protocol fuzz & SQL/hash hardening"
SOCK="$TMP_DIR/adv-daemon.sock"
DDB="$TMP_DIR/adv-daemon.sqlite"
"$STORE_BIN" daemon --socket "$SOCK" --db "$DDB" --max-clients 4 >/dev/null 2>&1 &
DPID=$!
for _ in $(seq 1 40); do [[ -S "$SOCK" ]] && break; sleep 0.05; done

python3 - "$SOCK" <<'PY'
import socket, struct, sys
sock_path = sys.argv[1]

def connect():
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(3.0)
    s.connect(sock_path)
    return s

# Client 1: truncated magic handshake
s1 = connect()
s1.sendall(b"\x01\x02")
s1.close()

# Client 2: bad magic
s2 = connect()
s2.sendall(struct.pack("<Q", 0xdeadbeef))
s2.close()

def handshake(s):
    s.sendall(struct.pack("<QQ", WORKER_MAGIC_1, PROTOCOL_VERSION))
    hdr = s.recv(16)
    assert len(hdr) == 16, f"bad handshake hdr: {hdr!r}"
    # client_features (0 strings)
    s.sendall(struct.pack("<Q", 0))
    # read server_features (0 strings)
    nfeat = struct.unpack("<Q", s.recv(8))[0]
    for _ in range(nfeat):
        ln = struct.unpack("<Q", s.recv(8))[0]
        pad = (8 - (ln % 8)) % 8
        s.recv(ln + pad)
    # obey_build_affinity=0, obey_reserve_space=0
    s.sendall(struct.pack("<QQ", 0, 0))
    # Drain until STDERR_LAST (0x616c7473)
    while True:
        tag_b = s.recv(8)
        if not tag_b:
            break
        tag = struct.unpack("<Q", tag_b)[0]
        if tag == 0x616c7473:
            break

# Client 3: valid handshake + oversized string length (> 65536 / huge u64)
WORKER_MAGIC_1 = 0x6e697863
PROTOCOL_VERSION = (1 << 8) | 38
s3 = connect()
handshake(s3)
# Op 1 (IsValidPath) with huge length
s3.sendall(struct.pack("<QQ", 1, 0xffffffff))
s3.close()

# Client 4: valid handshake + SQL/wildcard injection attempt in store path
s4 = connect()
handshake(s4)
bad_path = b"/nix/store/%' OR 1=1;--x"
pad = (8 - (len(bad_path) % 8)) % 8
s4.sendall(struct.pack("<QQ", 1, len(bad_path)) + bad_path + b"\x00" * pad)
resp = s4.recv(64)
s4.close()
assert len(resp) >= 8, "daemon did not respond to malformed path"
PY
wait "$DPID" || fail "daemon crashed on adversarial clients"
ok

echo "==> adversarial: shell & install.sh"
# shell missing input must exit non-zero
if "$STORE_BIN" shell --dry-run >/dev/null 2>&1; then
  fail "shell accepted missing input"
fi
ok

# install.sh must refuse tampered SHA256SUMS and leave prefix empty
TAMPER_SRC="$TMP_DIR/tamper-release"
TAMPER_PRE="$TMP_DIR/tamper-prefix"
mkdir -p "$TAMPER_SRC" "$TAMPER_PRE"
for b in bloody-nix-hash bloody-nix-eval bloody-nix-store bloody-switch bloody-init bloody-coreutils; do
  printf 'fake-%s\n' "$b" > "$TAMPER_SRC/$b"
done
(cd "$TAMPER_SRC" && sha256sum bloody-* > SHA256SUMS)
printf 'corrupted\n' > "$TAMPER_SRC/bloody-nix-hash"
if "$ROOT/scripts/install.sh" --local-dir "$TAMPER_SRC" --prefix "$TAMPER_PRE" >/dev/null 2>&1; then
  fail "install.sh accepted tampered binary"
fi
[ ! -e "$TAMPER_PRE/bin/bloody-nix-hash" ] || fail "install.sh wrote binary after checksum failure"
ok

echo "ok: adversarial CLI suite passed ($checks checks)"
