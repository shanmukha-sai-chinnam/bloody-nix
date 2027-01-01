#!/usr/bin/env bash
set -euo pipefail

# Assemble a deterministic BloodyOS control-plane rootfs for wsl-x86_64 or qemu-x86_64.
# Usage:
#   ./scripts/build_rootfs.sh [--target wsl-x86_64|qemu-x86_64] [--out DIR] [--hostname NAME] [--shell PATH] [--prebuilt-dir DIR]

CALLER_PWD="$PWD"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

TARGET="wsl-x86_64"
OUT_DIR="$ROOT_DIR/dist/os"
HOSTNAME="bloodyos"
SHELL_BIN=""
PREBUILT_DIR=""

resolve_caller_path() {
  local p="$1"
  if [[ "$p" == /* ]]; then
    printf '%s\n' "$p"
  else
    printf '%s/%s\n' "$CALLER_PWD" "$p"
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET="$2"; shift 2 ;;
    --out) OUT_DIR="$(resolve_caller_path "$2")"; shift 2 ;;
    --hostname) HOSTNAME="$2"; shift 2 ;;
    --shell) SHELL_BIN="$(resolve_caller_path "$2")"; shift 2 ;;
    --prebuilt-dir) PREBUILT_DIR="$(resolve_caller_path "$2")"; shift 2 ;;
    --help|-h)
      sed -n '4,6p' "$0" | sed 's/^# \?//'
      exit 0
      ;;
    *) echo "error: unknown flag '$1'" >&2; exit 1 ;;
  esac
done

case "$TARGET" in
  wsl-x86_64|qemu-x86_64) ;;
  *) echo "error: unsupported target '$TARGET' (expected wsl-x86_64 or qemu-x86_64)" >&2; exit 1 ;;
esac

command -v blood >/dev/null 2>&1 || { echo "error: blood not found on PATH" >&2; exit 1; }
mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/bnix-rootfs-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

ROOTFS="$WORK/rootfs"
BIN_DIR="$ROOTFS/bin"
SBIN_DIR="$ROOTFS/sbin"
mkdir -p \
  "$BIN_DIR" "$SBIN_DIR" "$ROOTFS/etc/bloody" \
  "$ROOTFS/nix/store" "$ROOTFS/nix/var/nix/profiles" \
  "$ROOTFS/mnt" "$ROOTFS/run" "$ROOTFS/proc" "$ROOTFS/sys" "$ROOTFS/dev" \
  "$ROOTFS/tmp" "$ROOTFS/root" "$ROOTFS/home/bloody" \
  "$ROOTFS/share/bloody/os"

if [[ -n "$PREBUILT_DIR" ]]; then
  echo "==> copying prebuilt BloodyOS control-plane binaries from $PREBUILT_DIR"
  for b in bloody-nix-hash bloody-nix-eval bloody-nix-store bloody-switch bloody-coreutils; do
    test -x "$PREBUILT_DIR/$b" || { echo "error: missing prebuilt binary $PREBUILT_DIR/$b" >&2; exit 1; }
    cp "$PREBUILT_DIR/$b" "$BIN_DIR/$b"
    chmod 0755 "$BIN_DIR/$b"
  done
  test -x "$PREBUILT_DIR/bloody-init" || { echo "error: missing prebuilt binary $PREBUILT_DIR/bloody-init" >&2; exit 1; }
  cp "$PREBUILT_DIR/bloody-init" "$SBIN_DIR/bloody-init"
  chmod 0755 "$SBIN_DIR/bloody-init"
else
  # Sequential builds win (~7.8s vs ~45s parallel) because Blood already uses BLOOD_JOBS internally.
  echo "==> building BloodyOS control-plane binaries (--release --lto thin)"
  blood build bloody_nix_hash.main --release --lto thin -o "$BIN_DIR/bloody-nix-hash"
  blood build bloody_nix_eval.main --release --lto thin -o "$BIN_DIR/bloody-nix-eval"
  blood build bloody_nix_store.main --release --lto thin -o "$BIN_DIR/bloody-nix-store"
  blood build bloody_switch.main --release --lto thin -o "$BIN_DIR/bloody-switch"
  blood build bloody_init.main --release --lto thin -o "$SBIN_DIR/bloody-init"
  blood build bloody_coreutils.main --release --lto thin -o "$BIN_DIR/bloody-coreutils"
fi

# Generate pure-Blood / JSON declarative OS config (zero runtime *.nix in BloodyOS).
"$BIN_DIR/bloody-switch" init-config "$TARGET" "$ROOTFS/share/bloody/os" >/dev/null
cp "$ROOT_DIR/os/targets/$TARGET/config.blood" "$ROOTFS/share/bloody/os/config.blood"

# Render initial system generation natively via bloody-switch rebuild --native
# (zero runtime .nix evaluation), and validate the service table via bloody-init.
REBUILD_OUT="$("$BIN_DIR/bloody-switch" rebuild \
  --store "$ROOTFS/nix/store" \
  --profile "$ROOTFS/nix/var/nix/profiles/system" \
  --current "$ROOTFS/run/current-system" \
  --etc "$ROOTFS/etc" \
  --native "$TARGET")"
echo "$REBUILD_OUT"
SYS_GEN1="$(printf '%s\n' "$REBUILD_OUT" | sed -n 's/.*(\([^)]*\)).*/\1/p')"
test -n "$SYS_GEN1" && test -d "$SYS_GEN1" || { echo "error: could not determine gen1 path from: $REBUILD_OUT" >&2; exit 1; }
"$SBIN_DIR/bloody-init" --check "$ROOTFS/etc/bloody/services.tsv"
# Rewrite host-prefixed symlinks produced during staging into rootfs-relative absolute links.
python3 -B - "$ROOTFS" "$SYS_GEN1" <<'PY'
import os, pathlib, sys
rootfs = pathlib.Path(sys.argv[1]).resolve()
prefix = str(rootfs)
for p in rootfs.rglob("*"):
    if p.is_symlink():
        tgt = os.readlink(p)
        if tgt.startswith(prefix):
            rel = tgt[len(prefix):] or "/"
            p.unlink()
            os.symlink(rel, p)
PY

# Bundle a POSIX /bin/sh so WSL2 and bloody-init can run shell commands inside the rootfs.
pick_shell() {
  if [[ -n "$SHELL_BIN" ]]; then
    printf '%s\n' "$SHELL_BIN"
    return 0
  fi
  if command -v busybox >/dev/null 2>&1; then
    command -v busybox
    return 0
  fi
  local cand
  for cand in $(compgen -G '/nix/store/*-busybox-*/bin/busybox' | LC_ALL=C sort || true); do
    if [[ -x "$cand" ]] && ! ldd "$cand" >/dev/null 2>&1; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  if [[ -x /bin/sh ]]; then
    printf '%s\n' /bin/sh
    return 0
  fi
  return 1
}

if CHOSEN_SHELL="$(pick_shell)"; then
  SHELL_BASE="$(basename "$CHOSEN_SHELL")"
  if [[ "$SHELL_BASE" == "busybox" ]]; then
    cp -L "$CHOSEN_SHELL" "$BIN_DIR/busybox"
    chmod 0755 "$BIN_DIR/busybox"
    ln -sfn busybox "$BIN_DIR/sh"
    ln -sfn busybox "$BIN_DIR/ash"
  else
    cp -L "$CHOSEN_SHELL" "$BIN_DIR/sh"
    chmod 0755 "$BIN_DIR/sh"
  fi
else
  echo "warn: no /bin/sh provider found; pass --shell PATH to bundle one" >&2
fi

# Bundle mount (needed by WSL2 /init for /mnt/c and fstab) when readable.
pick_mount() {
  local cand
  if command -v mount >/dev/null 2>&1; then
    cand="$(readlink -f "$(command -v mount)" || true)"
    if [[ -n "$cand" && -r "$cand" && -x "$cand" ]]; then
      printf '%s\n' "$cand"
      return 0
    fi
  fi
  for cand in $(compgen -G '/nix/store/*-util-linux-*-mount/bin/mount' | LC_ALL=C sort || true); do
    if [[ -r "$cand" && -x "$cand" ]]; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  return 1
}

if CHOSEN_MOUNT="$(pick_mount)"; then
  cp -L "$CHOSEN_MOUNT" "$BIN_DIR/mount"
  chmod 0755 "$BIN_DIR/mount"
fi

# Symlink Blood-native argv[0]-dispatched applets to bloody-coreutils.
# All 40 POSIX-compatible applets run pure Blood; `chmod` remains on GNU
# coreutils until symbolic mode parsing (`+x`, `-R`) is added.
for applet in \
  tar gzip gunzip zcat \
  echo true false pwd cat ls mkdir rm cp mv ln touch stat \
  basename dirname head tail wc sha256sum readlink grep \
  printenv env which hostname uname id sort uniq seq cut tee tr \
  diff find sed; do
  ln -sfn bloody-coreutils "$BIN_DIR/$applet"
done

# Bundle multi-call GNU coreutils (ls, cat, id, uname, env, mkdir, ...) when present.
COREUTILS_BIN=""
for cand in $(compgen -G '/nix/store/*-coreutils-[0-9]*/bin/coreutils' | LC_ALL=C sort || true); do
  if [[ -r "$cand" && -x "$cand" ]]; then
    COREUTILS_BIN="$cand"
    break
  fi
done
if [[ -n "$COREUTILS_BIN" ]]; then
  COREUTILS_DIR="$(dirname "$COREUTILS_BIN")"
  cp -L "$COREUTILS_BIN" "$BIN_DIR/coreutils"
  chmod 0755 "$BIN_DIR/coreutils"
  for applet in $(ls -1 "$COREUTILS_DIR" | LC_ALL=C sort); do
    [[ "$applet" == "coreutils" ]] && continue
    [[ -e "$BIN_DIR/$applet" || -L "$BIN_DIR/$applet" ]] && continue
    ln -sfn coreutils "$BIN_DIR/$applet"
  done
fi

# Bundle essential interactive POSIX tools, compression, inspection, editor,
# networking/TLS, and crypto tools (minimal working OS set, not full nixpkgs).
for tool in \
  cp cat rm \
  grep sed awk find xargs \
  xz zstd bzip2 \
  diff cmp patch less which ps free jq nano \
  curl ip ssh openssl; do
  if [[ -e "$BIN_DIR/$tool" || -L "$BIN_DIR/$tool" ]]; then
    continue
  fi
  if command -v "$tool" >/dev/null 2>&1; then
    TOOL_SRC="$(readlink -f "$(command -v "$tool")" || true)"
    if [[ -n "$TOOL_SRC" && -r "$TOOL_SRC" && -x "$TOOL_SRC" ]]; then
      cp -L "$TOOL_SRC" "$BIN_DIR/$tool"
      chmod 0755 "$BIN_DIR/$tool"
    fi
  fi
done

# Bundle ELF dynamic linker (PT_INTERP) and shared libraries for every binary in /bin and /sbin.
copy_elf_deps() {
  local bin="$1"
  local interp lib
  if command -v readelf >/dev/null 2>&1; then
    interp="$(readelf -l "$bin" 2>/dev/null | sed -n 's/.*program interpreter: \([^]]*\).*/\1/p' || true)"
    if [[ -n "$interp" && -e "$interp" ]]; then
      mkdir -p "$ROOTFS$(dirname "$interp")"
      if [[ ! -e "$ROOTFS$interp" ]]; then
        cp -L "$interp" "$ROOTFS$interp"
        chmod 0755 "$ROOTFS$interp"
      fi
    fi
  fi
  if command -v ldd >/dev/null 2>&1; then
    while IFS= read -r lib; do
      [[ -n "$lib" && -e "$lib" ]] || continue
      mkdir -p "$ROOTFS$(dirname "$lib")"
      if [[ ! -e "$ROOTFS$lib" ]]; then
        cp -L "$lib" "$ROOTFS$lib"
        chmod 0755 "$ROOTFS$lib"
      fi
    done < <(ldd "$bin" 2>/dev/null | awk '/=> \//{print $3} /^[[:space:]]*\//{print $1}' || true)
  fi
}

for b in "$BIN_DIR"/* "$SBIN_DIR"/*; do
  [[ -f "$b" && ! -L "$b" ]] || continue
  copy_elf_deps "$b"
done

# Bundle glibc NSS modules (for DNS resolution via /etc/nsswitch.conf) matching
# every glibc store path already pulled in by copy_elf_deps.
for gdir in "$ROOTFS"/nix/store/*-glibc-*/lib; do
  [[ -d "$gdir" ]] || continue
  host_gdir="${gdir#"$ROOTFS"}"
  for nss in libnss_dns.so.2 libnss_files.so.2 libresolv.so.2; do
    if [[ -e "$host_gdir/$nss" && ! -e "$gdir/$nss" ]]; then
      cp -L "$host_gdir/$nss" "$gdir/$nss"
      chmod 0755 "$gdir/$nss"
    fi
  done
done

# Bundle TLS root CA certificates so curl HTTPS works inside BloodyOS.
for ca in /etc/ssl/certs/ca-bundle.crt /etc/ssl/certs/ca-certificates.crt; do
  if [[ -r "$ca" ]]; then
    mkdir -p "$ROOTFS/etc/ssl/certs"
    cp -L "$ca" "$ROOTFS/etc/ssl/certs/ca-bundle.crt"
    chmod 0644 "$ROOTFS/etc/ssl/certs/ca-bundle.crt"
    ln -sfn ca-bundle.crt "$ROOTFS/etc/ssl/certs/ca-certificates.crt"
    break
  fi
done

# Ensure non-root users (e.g., default WSL user 'bloody') can read /etc, gen1, and /share,
# while preserving executable bits on bundled runtime libraries and sticky bit on /tmp.
find "$ROOTFS/etc" "$SYS_GEN1" "$ROOTFS/share" -type d -exec chmod 0755 {} +
find "$ROOTFS/etc" "$SYS_GEN1" "$ROOTFS/share" -type f -exec chmod 0644 {} +
chmod 1777 "$ROOTFS/tmp"

# Package deterministically.
TAR_OPTS=(--sort=name --mtime='@1' --owner=0 --group=0 --numeric-owner)
if [[ "$TARGET" == "wsl-x86_64" ]]; then
  ARCHIVE="$OUT_DIR/bloodyos-wsl-x86_64.tar.gz"
  tar "${TAR_OPTS[@]}" -C "$ROOTFS" -cf - . | gzip -n > "$ARCHIVE"
  (cd "$OUT_DIR" && sha256sum "$(basename "$ARCHIVE")" > SHA256SUMS.wsl && sha256sum -c SHA256SUMS.wsl)
  echo "ok: built WSL2 rootfs tarball -> $ARCHIVE"
  echo "    import on Windows host: wsl --import BloodyOS C:\\BloodyOS $ARCHIVE"
else
  ARCHIVE="$OUT_DIR/bloodyos-qemu-x86_64.tar.gz"
  cat > "$SBIN_DIR/bloody-stage1" <<'EOF'
#!/bin/sh
/bin/mount -t devtmpfs devtmpfs /dev 2>/dev/null || true
/bin/mount -t proc proc /proc 2>/dev/null || true
/bin/mount -t sysfs sysfs /sys 2>/dev/null || true
/bin/mount -t tmpfs tmpfs /run 2>/dev/null || true
/bin/mount -t tmpfs tmpfs /tmp 2>/dev/null || true
/sbin/bloody-init --boot || true
echo "BloodyOS QEMU stage1 complete"
exec /bin/sh -i
EOF
  chmod 0755 "$SBIN_DIR/bloody-stage1"
  tar "${TAR_OPTS[@]}" -C "$ROOTFS" -cf - . | gzip -n > "$ARCHIVE"
  cat > "$OUT_DIR/qemu.args" <<'EOF'
-machine q35
-cpu max
-m 1024
-nographic
-serial mon:stdio
-nic user,model=virtio-net-pci
-append "console=ttyS0 rdinit=/sbin/bloody-stage1"
EOF
  if command -v cpio >/dev/null 2>&1; then
    INITRD="$OUT_DIR/bloodyos-initramfs.cpio.gz"
    (cd "$ROOTFS" && find . -print0 | LC_ALL=C sort -z | cpio --null -o -H newc --owner=0:0 2>/dev/null | gzip -n > "$INITRD")
    (cd "$OUT_DIR" && sha256sum "$(basename "$ARCHIVE")" "$(basename "$INITRD")" qemu.args > SHA256SUMS.qemu && sha256sum -c SHA256SUMS.qemu)
    echo "ok: built QEMU rootfs + initramfs -> $INITRD"
  else
    (cd "$OUT_DIR" && sha256sum "$(basename "$ARCHIVE")" qemu.args > SHA256SUMS.qemu && sha256sum -c SHA256SUMS.qemu)
    echo "ok: built QEMU rootfs tarball + qemu.args -> $ARCHIVE (install cpio for initramfs.cpio.gz)"
  fi
fi
