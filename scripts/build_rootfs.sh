#!/usr/bin/env bash
set -euo pipefail

# Assemble a deterministic BloodyOS control-plane rootfs for wsl-x86_64 or qemu-x86_64.
# Usage:
#   ./scripts/build_rootfs.sh [--target wsl-x86_64|qemu-x86_64] [--out DIR] [--hostname NAME]

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

TARGET="wsl-x86_64"
OUT_DIR="$ROOT_DIR/dist/os"
HOSTNAME="bloodyos"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET="$2"; shift 2 ;;
    --out) OUT_DIR="$2"; shift 2 ;;
    --hostname) HOSTNAME="$2"; shift 2 ;;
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/bnix-rootfs-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

ROOTFS="$WORK/rootfs"
BIN_DIR="$ROOTFS/bin"
SBIN_DIR="$ROOTFS/sbin"
mkdir -p \
  "$BIN_DIR" "$SBIN_DIR" "$ROOTFS/etc/bloody" \
  "$ROOTFS/nix/store" "$ROOTFS/nix/var/nix/profiles" \
  "$ROOTFS/run" "$ROOTFS/proc" "$ROOTFS/sys" "$ROOTFS/dev" \
  "$ROOTFS/tmp" "$ROOTFS/root" "$ROOTFS/home/bloody" \
  "$ROOTFS/share/bloody/os"

echo "==> building BloodyOS control-plane binaries (--release)"
blood build bloody_nix_hash.main --release -o "$BIN_DIR/bloody-nix-hash"
blood build bloody_nix_eval.main --release -o "$BIN_DIR/bloody-nix-eval"
blood build bloody_nix_store.main --release -o "$BIN_DIR/bloody-nix-store"
blood build bloody_switch.main --release -o "$BIN_DIR/bloody-switch"
blood build bloody_init.main --release -o "$SBIN_DIR/bloody-init"

# Copy declarative OS modules & target manifest evaluated by bloody-nix-eval.
cp -r "$ROOT_DIR/os/modules" "$ROOT_DIR/os/pkgs" "$ROOT_DIR/os/targets" "$ROOTFS/share/bloody/os/"

# Render initial system generation via bloody-switch and validate service table via bloody-init.
SYS_GEN1="$ROOTFS/nix/store/00000000000000000000000000000000-bloodyos-system-0.1"
"$BIN_DIR/bloody-switch" init-etc "$SYS_GEN1" "$HOSTNAME"
printf 'control-plane\t/bin/bloody-switch list-generations\tnever\t0\n' > "$ROOTFS/etc/bloody/services.tsv"
"$SBIN_DIR/bloody-init" --check "$ROOTFS/etc/bloody/services.tsv"

# Populate /etc files directly from generation 1 (relative symlinks inside rootfs).
"$BIN_DIR/bloody-switch" switch \
  --profile "$ROOTFS/nix/var/nix/profiles/system" \
  --current "$ROOTFS/run/current-system" \
  --etc "$ROOTFS/etc" \
  "$SYS_GEN1"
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

# Ensure non-root users (e.g., default WSL user 'bloody') can read /etc and /share.
find "$ROOTFS/etc" "$ROOTFS/nix/store" "$ROOTFS/share" -type d -exec chmod 0755 {} +
find "$ROOTFS/etc" "$ROOTFS/nix/store" "$ROOTFS/share" -type f -exec chmod 0644 {} +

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
  tar "${TAR_OPTS[@]}" -C "$ROOTFS" -cf - . | gzip -n > "$ARCHIVE"
  cat > "$OUT_DIR/qemu.args" <<'EOF'
-machine q35
-m 1024
-nographic
-serial mon:stdio
-nic user,model=virtio-net-pci
-append "console=ttyS0 init=/sbin/bloody-init"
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
