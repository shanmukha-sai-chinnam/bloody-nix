#!/usr/bin/env bash
set -euo pipefail

# Double-bootstrap verification (Phase G exit gate):
#   Stage 1: Build BloodyOS WSL2 rootfs with the host toolchain.
#   Stage 2: Inside an isolated unshare+chroot of Stage 1 BloodyOS, rebuild all
#            5 BloodyOS binaries (bloody-nix-{hash,eval,store}, bloody-switch,
#            bloody-init) from clean sources and verify exact SHA-256 parity
#            against Stage 1 plus live Stage 2 execution inside BloodyOS.
#
# Usage: ./scripts/bootstrap_check.sh [--keep-workdir]

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

KEEP=0
if [[ "${1:-}" == "--keep-workdir" ]]; then
  KEEP=1
fi

command -v blood >/dev/null 2>&1 || { echo "error: blood not found on PATH" >&2; exit 1; }
command -v unshare >/dev/null 2>&1 || { echo "error: unshare not found" >&2; exit 1; }
command -v chroot >/dev/null 2>&1 || { echo "error: chroot not found" >&2; exit 1; }
command -v clang >/dev/null 2>&1 || { echo "error: clang not found" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/bnix-bootstrap-XXXXXX")"
if [[ "$KEEP" -eq 0 ]]; then
  trap 'rm -rf "$WORK"' EXIT
else
  echo "info: keeping workdir $WORK"
fi

echo "==> 1. Build Stage 1 BloodyOS rootfs"
./scripts/build_rootfs.sh --target wsl-x86_64 --out "$WORK/stage1-out" >/dev/null

STAGE1="$WORK/stage1-root"
mkdir -p "$STAGE1"
tar -xzpf "$WORK/stage1-out/bloodyos-wsl-x86_64.tar.gz" -C "$STAGE1"

echo "==> 2. Stage clean sources + read-only toolchain mounts for Stage 2"
mkdir -p "$STAGE1/src" "$STAGE1/opt/blood" "$STAGE1/opt/clang-bin" "$STAGE1/tmp/bhome/.cache" "$STAGE1/tmp/stage2"
# Copy tracked workspace inputs (no dist/, no upstream/, no .git/).
for item in workspace.blood package.lock crates os spec lib tests scripts; do
  cp -a "$ROOT_DIR/$item" "$STAGE1/src/$item"
done
mkdir -p "$STAGE1/tmp/bhome/.cache/blood"
cp -a "$HOME/.cache/blood/v1" "$STAGE1/tmp/bhome/.cache/blood/v1"
chmod -R a+rX "$STAGE1/tmp/bhome"
chmod 1777 "$STAGE1/tmp"

CLANG_REAL="$(readlink -f "$(command -v clang)")"
CLANG_DIR="$(dirname "$CLANG_REAL")"
LLD_DIR=""
if command -v ld.lld >/dev/null 2>&1; then
  LLD_REAL="$(readlink -f "$(command -v ld.lld)")"
  LLD_DIR="$(dirname "$LLD_REAL")"
fi
BLOOD_HOME="${BLOOD_HOME:-$HOME/.blood}"
STAGE1_BLOOD_PATH="/opt/blood/bin:$CLANG_DIR${LLD_DIR:+:$LLD_DIR}:/bin:/sbin:/usr/bin:/usr/sbin"

# Build the mount commands to run inside an unprivileged user+mount namespace.
MOUNT_SCRIPT="$WORK/run_stage2.sh"
cat > "$MOUNT_SCRIPT" <<EOF
#!/usr/bin/env bash
set -euo pipefail
mount --bind "$BLOOD_HOME" "$STAGE1/opt/blood"
mount -o remount,ro,bind "$STAGE1/opt/blood" 2>/dev/null || true
touch "$STAGE1/dev/null"
mount --bind /dev/null "$STAGE1/dev/null"
ln -sfn /proc/self/fd "$STAGE1/dev/fd"
mkdir -p "$STAGE1/proc"
mount --rbind /proc "$STAGE1/proc"
EOF

if [[ "$CLANG_REAL" == /nix/store/* ]] && command -v nix-store >/dev/null 2>&1; then
  CLOSURES="$(nix-store -qR "$CLANG_REAL")"
  if [[ -n "${LLD_REAL:-}" ]]; then
    CLOSURES="$CLOSURES $(nix-store -qR "$LLD_REAL")"
  fi
  for p in $(printf '%s\n' $CLOSURES | sort -u); do
    target="$STAGE1$p"
    if [[ -d "$p" ]]; then
      echo "mkdir -p '$target' && mount --bind '$p' '$target' && (mount -o remount,ro,bind '$target' 2>/dev/null || true)" >> "$MOUNT_SCRIPT"
    elif [[ -f "$p" ]]; then
      echo "mkdir -p '$(dirname "$target")' && touch '$target' && mount --bind '$p' '$target' && (mount -o remount,ro,bind '$target' 2>/dev/null || true)" >> "$MOUNT_SCRIPT"
    fi
  done
  # Ensure /lib64/ld-linux-x86-64.so.2 exists inside the chroot for the blood binary.
  GLIBC_LD="$(compgen -G "$STAGE1/nix/store/*-glibc-*/lib/ld-linux-x86-64.so.2" | LC_ALL=C sort | head -n1 || true)"
  if [[ -n "$GLIBC_LD" ]]; then
    mkdir -p "$STAGE1/lib64"
    ln -sfn "${GLIBC_LD#"$STAGE1"}" "$STAGE1/lib64/ld-linux-x86-64.so.2"
  fi
  # Ensure nix-shell/host dynamic libs needed by blood binary itself are available.
  BLOOD_REAL="$(readlink -f "$(command -v blood)")"
  for p in $(nix-store -qR "$(dirname "$BLOOD_REAL")" 2>/dev/null || true); do
    target="$STAGE1$p"
    [[ -e "$target" ]] && continue
    if [[ -d "$p" ]]; then
      echo "mkdir -p '$target' && mount --bind '$p' '$target' && (mount -o remount,ro,bind '$target' 2>/dev/null || true)" >> "$MOUNT_SCRIPT"
    fi
  done
else
  for d in /usr /lib /lib64; do
    [[ -d "$d" ]] && echo "mkdir -p '$STAGE1$d' && mount --bind '$d' '$STAGE1$d' && (mount -o remount,ro,bind '$STAGE1$d' 2>/dev/null || true)" >> "$MOUNT_SCRIPT"
  done
fi

cat >> "$MOUNT_SCRIPT" <<EOF
echo "==> 3. Build Stage 2 binaries INSIDE BloodyOS chroot"
chroot "$STAGE1" /bin/sh -eu -c '
  export HOME=/tmp/bhome
  export PATH="$STAGE1_BLOOD_PATH"
  export XDG_CACHE_HOME=/tmp/bhome/.cache
  cd /src
  blood --version
  blood build bloody_nix_hash.main --release --lto off -o /tmp/stage2/bloody-nix-hash
  blood build bloody_nix_eval.main --release --lto off -o /tmp/stage2/bloody-nix-eval
  blood build bloody_nix_store.main --release --lto off -o /tmp/stage2/bloody-nix-store
  blood build bloody_switch.main --release --lto off -o /tmp/stage2/bloody-switch
  blood build bloody_init.main --release --lto off -o /tmp/stage2/bloody-init
  blood build bloody_coreutils.main --release --lto off -o /tmp/stage2/bloody-coreutils
  echo "==> 4. Exercise Stage 2 binaries inside BloodyOS"
  /tmp/stage2/bloody-nix-hash path --type sha256 --sri /share/bloody/os/modules > /tmp/stage2/hash.out
  /tmp/stage2/bloody-nix-eval --json --file /share/bloody/os/targets/wsl-x86_64/config.nix > /tmp/stage2/eval.out
  /tmp/stage2/bloody-switch rebuild --dry-run /share/bloody/os/targets/wsl-x86_64/config.nix > /tmp/stage2/rebuild.out
  /tmp/stage2/bloody-init --run /etc/bloody/services.tsv > /tmp/stage2/init.out
  cat /tmp/stage2/hash.out
  cat /tmp/stage2/rebuild.out
  cat /tmp/stage2/init.out
'
EOF
chmod +x "$MOUNT_SCRIPT"

unshare -rmU bash "$MOUNT_SCRIPT"

echo "==> 5. Compare Stage 1 vs Stage 2 SHA-256 & outputs"
MISMATCH=0
for spec in \
  "bin/bloody-nix-hash:bloody-nix-hash" \
  "bin/bloody-nix-eval:bloody-nix-eval" \
  "bin/bloody-nix-store:bloody-nix-store" \
  "bin/bloody-switch:bloody-switch" \
  "bin/bloody-coreutils:bloody-coreutils" \
  "sbin/bloody-init:bloody-init"; do
  s1="$STAGE1/${spec%%:*}"
  s2="$STAGE1/tmp/stage2/${spec##*:}"
  h1="$(sha256sum "$s1" | awk '{print $1}')"
  h2="$(sha256sum "$s2" | awk '{print $1}')"
  if [[ "$h1" == "$h2" ]]; then
    echo "ok (bit-for-bit): ${spec##*:}  $h1"
  else
    echo "DIFF: ${spec##*:}  stage1=$h1  stage2=$h2" >&2
    echo "  sizes: stage1=$(stat -c '%s' "$s1") stage2=$(stat -c '%s' "$s2")" >&2
    if command -v readelf >/dev/null 2>&1; then
      python3 -B - "$s1" "$s2" >&2 <<'PY'
import re, subprocess, sys
def sections(p):
    out = subprocess.check_output(["readelf", "-SW", p], text=True, errors="replace")
    res = {}
    for line in out.splitlines():
        m = re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+\S+\s+[0-9a-f]+\s+[0-9a-f]+\s+([0-9a-f]+)", line)
        if m:
            res[m.group(1)] = int(m.group(2), 16)
    return res
a, b = sections(sys.argv[1]), sections(sys.argv[2])
for k in sorted(set(a) | set(b)):
    va, vb = a.get(k, -1), b.get(k, -1)
    if va != vb:
        print(f"  sec {k}: stage1={va:#x} stage2={vb:#x} delta={vb-va:+d}")
for label, args in [("interp", ["-p", ".interp"]), ("comment", ["-p", ".comment"]), ("needed", ["-d"])]:
    oa = subprocess.check_output(["readelf", *args, sys.argv[1]], text=True, errors="replace")
    ob = subprocess.check_output(["readelf", *args, sys.argv[2]], text=True, errors="replace")
    if oa != ob:
        print(f"  diff {label}:")
        sa, sb = set(oa.splitlines()), set(ob.splitlines())
        for l in sorted(sa - sb)[:10]:
            print(f"    - {l.strip()}")
        for l in sorted(sb - sa)[:10]:
            print(f"    + {l.strip()}")
PY
    fi
    if command -v strings >/dev/null 2>&1; then
      python3 -B - "$s1" "$s2" >&2 <<'PY'
import subprocess, sys
def strs(p):
    return set(subprocess.check_output(["strings", "-n", "6", p], text=True, errors="replace").splitlines())
a, b = strs(sys.argv[1]), strs(sys.argv[2])
only_a = sorted(a - b)
only_b = sorted(b - a)
print(f"  strings: only_stage1={len(only_a)} only_stage2={len(only_b)}")
for l in only_a[:12]:
    print(f"    - {l}")
for l in only_b[:12]:
    print(f"    + {l}")
PY
    fi
    MISMATCH=1
  fi
done

# Always verify functional parity between Stage 1 and Stage 2 outputs.
diff -u <("$STAGE1/bin/bloody-nix-hash" path --type sha256 --sri "$ROOT_DIR/os/modules") "$STAGE1/tmp/stage2/hash.out"
grep -q 'control-plane: with exit code 0 -> ServiceState.Stopped' "$STAGE1/tmp/stage2/init.out"
grep -q '^dry-run: /nix/store/.*-bloodyos-system-0.1 ' "$STAGE1/tmp/stage2/rebuild.out"

if [[ "$MISMATCH" -ne 0 ]]; then
  echo "FAIL: Stage 1 and Stage 2 binaries differ" >&2
  exit 1
fi
echo "ok: double-bootstrap self-hosting PASSED (6/6 binaries bit-for-bit identical!)"
