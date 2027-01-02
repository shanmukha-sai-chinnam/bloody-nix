#!/usr/bin/env bash
set -euo pipefail

# Smoke-test dist/os/bloodyos-initramfs.cpio.gz on a Linux x86_64 bzImage in QEMU.
# Usage:
#   ./scripts/test_qemu.sh [--kernel PATH] [--initrd PATH] [--timeout SEC]
#
# Resolves qemu-system-x86_64 and bzImage from flags, PATH, or cached /nix/store paths.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

KERNEL="${BLOODY_KERNEL:-}"
INITRD="$ROOT_DIR/dist/os/bloodyos-initramfs.cpio.gz"
TIMEOUT_SEC="20"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --kernel) KERNEL="$2"; shift 2 ;;
    --initrd) INITRD="$2"; shift 2 ;;
    --timeout) TIMEOUT_SEC="$2"; shift 2 ;;
    --help|-h)
      sed -n '4,8p' "$0" | sed 's/^# \?//'
      exit 0
      ;;
    *) echo "error: unknown flag '$1'" >&2; exit 1 ;;
  esac
done

QEMU="${BLOODY_QEMU:-$(command -v qemu-system-x86_64 || true)}"
if [[ -z "$QEMU" ]]; then
  shopt -s nullglob
  QEMU_CANDS=(/nix/store/*-qemu-*/bin/qemu-system-x86_64)
  shopt -u nullglob
  QEMU="$(printf '%s\n' "${QEMU_CANDS[@]}" | LC_ALL=C sort | tail -n1 || true)"
fi
[[ -x "$QEMU" ]] || { echo "error: qemu-system-x86_64 not found (enter nix-shell or set BLOODY_QEMU)" >&2; exit 1; }

if [[ -z "$KERNEL" ]]; then
  shopt -s nullglob
  KERNEL_CANDS=(/nix/store/*-linux-*/bzImage)
  shopt -u nullglob
  KERNEL="$(printf '%s\n' "${KERNEL_CANDS[@]}" | LC_ALL=C sort | tail -n1 || true)"
fi
[[ -f "$KERNEL" ]] || { echo "error: bzImage not found (pass --kernel PATH or set BLOODY_KERNEL)" >&2; exit 1; }
[[ -f "$INITRD" ]] || { echo "error: initramfs missing at $INITRD (run ./scripts/build_rootfs.sh --target qemu-x86_64)" >&2; exit 1; }

LOG="$(mktemp "${TMPDIR:-/tmp}/bnix-qemu-smoke-XXXXXX.log")"
trap 'rm -f "$LOG"' EXIT

echo "==> booting $INITRD on $KERNEL"
timeout "${TIMEOUT_SEC}s" "$QEMU" \
  -kernel "$KERNEL" \
  -initrd "$INITRD" \
  -machine q35 -cpu max -m 512 -nographic -monitor none -serial "file:$LOG" -no-reboot \
  -append "console=ttyS0 rdinit=/sbin/bloody-stage1 panic=-1" \
  </dev/null >/dev/null 2>&1 || true

grep -q 'BloodyOS booting' "$LOG" || { echo "FAIL: missing boot banner" >&2; tail -n 30 "$LOG" >&2; exit 1; }
grep -q 'control-plane: with exit code 0 -> ServiceState.Stopped' "$LOG" || { echo "FAIL: control-plane service did not complete cleanly" >&2; tail -n 30 "$LOG" >&2; exit 1; }
grep -q 'BloodyOS init ready (PID 1)' "$LOG" || { echo "FAIL: PID 1 ready marker missing" >&2; tail -n 30 "$LOG" >&2; exit 1; }
grep -q 'BusyBox v' "$LOG" || { echo "FAIL: ash shell banner missing" >&2; tail -n 30 "$LOG" >&2; exit 1; }

echo "ok: QEMU Linux boot smoke test passed"
grep -E 'BloodyOS |control-plane:|BusyBox ' "$LOG"
