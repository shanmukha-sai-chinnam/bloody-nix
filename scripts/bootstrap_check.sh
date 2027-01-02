#!/usr/bin/env bash
set -euo pipefail

# Double-bootstrap verification (Phase G exit gate):
#   Stage 1: Build BloodyOS WSL2 rootfs with the host toolchain.
#   Stage 2: Inside an isolated unshare+chroot of Stage 1 BloodyOS, rebuild all
#            5 BloodyOS binaries (bloody-nix-{hash,eval,store}, bloody-switch,
#            bloody-init) from clean sources and verify exact SHA-256 parity
#            against Stage 1 plus live Stage 2 execution inside BloodyOS.
#
# Usage: ./scripts/bootstrap_check.sh [--keep-workdir] [--prebuilt-dir DIR]

CALLER_PWD="$PWD"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

KEEP=0
PREBUILT_DIR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --keep-workdir) KEEP=1; shift ;;
    --prebuilt-dir)
      if [[ "$2" == /* ]]; then PREBUILT_DIR="$2"; else PREBUILT_DIR="$CALLER_PWD/$2"; fi
      shift 2
      ;;
    *) echo "error: unknown flag '$1'" >&2; exit 1 ;;
  esac
done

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
if [[ -n "$PREBUILT_DIR" ]]; then
  ./scripts/build_rootfs.sh --target wsl-x86_64 --prebuilt-dir "$PREBUILT_DIR" --out "$WORK/stage1-out" >/dev/null
else
  ./scripts/build_rootfs.sh --target wsl-x86_64 --out "$WORK/stage1-out" >/dev/null
fi

STAGE1="$WORK/stage1-root"
mkdir -p "$STAGE1"
tar -xzpf "$WORK/stage1-out/bloodyos-wsl-x86_64.tar.gz" -C "$STAGE1"

echo "==> 2. Stage clean sources + read-only toolchain mounts for Stage 2"
mkdir -p "$STAGE1/src" "$STAGE1/opt/blood" "$STAGE1/opt/clang-bin" "$STAGE1/tmp/bhome/.cache" "$STAGE1/tmp/stage2"
# Copy tracked workspace inputs (no dist/, no upstream/, no .git/).
for item in workspace.blood package.lock crates os spec tests scripts; do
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
BLOOD_REAL="$(readlink -f "$(command -v blood)")"
BLOOD_DIR="$(dirname "$BLOOD_REAL")"
mkdir -p "$STAGE1/opt/blood-bin"
STAGE1_BLOOD_PATH="/opt/blood-bin:/opt/blood/bin:$CLANG_DIR${LLD_DIR:+:$LLD_DIR}:/bin:/sbin:/usr/bin:/usr/sbin"

# Build the mount commands to run inside an unprivileged user+mount namespace.
MOUNT_SCRIPT="$WORK/run_stage2.sh"
cat > "$MOUNT_SCRIPT" <<EOF
#!/usr/bin/env bash
set -euo pipefail
mount --bind "$BLOOD_HOME" "$STAGE1/opt/blood"
mount -o remount,ro,bind "$STAGE1/opt/blood" 2>/dev/null || true
mount --bind "$BLOOD_DIR" "$STAGE1/opt/blood-bin"
mount -o remount,ro,bind "$STAGE1/opt/blood-bin" 2>/dev/null || true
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
  # Ensure /lib64/ld-linux-x86-64.so.2 and glibc DT_NEEDED libs exist inside the chroot for the blood binary.
  shopt -s nullglob
  GLIBC_CANDS=("$STAGE1"/nix/store/*-glibc-*/lib/ld-linux-x86-64.so.2)
  shopt -u nullglob
  GLIBC_LD="$(printf '%s\n' "${GLIBC_CANDS[@]}" | LC_ALL=C sort | head -n1 || true)"
  if [[ -n "$GLIBC_LD" ]]; then
    mkdir -p "$STAGE1/lib64"
    ln -sfn "${GLIBC_LD#"$STAGE1"}" "$STAGE1/lib64/ld-linux-x86-64.so.2"
  fi
  BLOOD_REAL="$(readlink -f "$(command -v blood)")"
  for lib_host in $(ldd "$BLOOD_REAL" 2>/dev/null | awk '/=> \//{print $3}' || true); do
    [[ -f "$lib_host" ]] || continue
    target="$STAGE1$lib_host"
    echo "mkdir -p '$(dirname "$target")' && ([ -e '$target' ] || (touch '$target' && mount --bind '$lib_host' '$target' && (mount -o remount,ro,bind '$target' 2>/dev/null || true)))" >> "$MOUNT_SCRIPT"
    mkdir -p "$STAGE1/lib64"
    ln -sfn "$lib_host" "$STAGE1/lib64/$(basename "$lib_host")"
  done
  # Ensure nix-shell/host dynamic libs needed by blood binary itself are available.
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
  STAGE1_BLOOD_PATH="/opt/blood-bin:/opt/blood/bin:/usr/bin:/usr/sbin:/bin:/sbin${CLANG_DIR:+:$CLANG_DIR}"
fi

cat >> "$MOUNT_SCRIPT" <<EOF
echo "==> 3. Build Stage 2 binaries INSIDE BloodyOS chroot"
chroot "$STAGE1" /bin/sh -eu -c '
  export HOME=/tmp/bhome
  export TMPDIR=/tmp
  export PATH="$STAGE1_BLOOD_PATH"
  export XDG_CACHE_HOME=/tmp/bhome/.cache
  cd /src
  blood --version
  command -v clang && clang --version | head -n1
  command -v ld.lld && ld.lld --version | head -n1
  blood build bloody_nix_hash.main --release --lto thin -o /tmp/stage2/bloody-nix-hash
  blood build bloody_nix_eval.main --release --lto thin -o /tmp/stage2/bloody-nix-eval
  blood build bloody_nix_store.main --release --lto thin -o /tmp/stage2/bloody-nix-store
  blood build bloody_switch.main --release --lto thin -o /tmp/stage2/bloody-switch
  blood build bloody_init.main --release --lto thin -o /tmp/stage2/bloody-init
  blood build bloody_coreutils.main --release --lto thin -o /tmp/stage2/bloody-coreutils
  echo "==> 4. Exercise Stage 2 binaries inside BloodyOS"
  /tmp/stage2/bloody-nix-hash path --type sha256 --sri /share/bloody/os > /tmp/stage2/hash.out
  /tmp/stage2/bloody-switch rebuild --dry-run --json /share/bloody/os/config.json > /tmp/stage2/rebuild.out
  /tmp/stage2/bloody-switch rebuild --dry-run --native wsl-x86_64 > /tmp/stage2/rebuild-native.out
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
      echo "  dyn-syms diff:" >&2
      diff -u <(readelf --dyn-syms "$s1" 2>/dev/null | awk 'NR>3 {print $8}' | sort) \
              <(readelf --dyn-syms "$s2" 2>/dev/null | awk 'NR>3 {print $8}' | sort) >&2 || true
    fi
    if command -v strings >/dev/null 2>&1; then
      echo "  BLOOD_PROFILE stage1=$(strings "$s1" | grep -c '^BLOOD_PROFILE_' || true) stage2=$(strings "$s2" | grep -c '^BLOOD_PROFILE_' || true)" >&2
    fi
    MISMATCH=1
  fi
done

# Always verify functional parity between Stage 1 and Stage 2 outputs.
diff -u <("$STAGE1/bin/bloody-nix-hash" path --type sha256 --sri "$STAGE1/share/bloody/os") "$STAGE1/tmp/stage2/hash.out"
grep -q 'control-plane: with exit code 0 -> ServiceState.Stopped' "$STAGE1/tmp/stage2/init.out"
grep -q '^dry-run: /nix/store/.*-bloodyos-system-0.1 ' "$STAGE1/tmp/stage2/rebuild.out"
diff -u "$STAGE1/tmp/stage2/rebuild.out" "$STAGE1/tmp/stage2/rebuild-native.out"

if [[ "$MISMATCH" -ne 0 ]]; then
  echo "FAIL: Stage 1 and Stage 2 binaries differ" >&2
  exit 1
fi
echo "ok: double-bootstrap self-hosting PASSED (6/6 binaries bit-for-bit identical!)"
