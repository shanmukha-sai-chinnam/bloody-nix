#!/usr/bin/env bash
set -euo pipefail

# Phase G end-to-end BloodyOS verification suite:
#   1. Deterministic double-build check (wsl-x86_64 SHA-256 match)
#   2. Rootfs symlink hygiene & non-root readability (0755/0644)
#   3. Extracted bloody-nix-eval parity vs nix 2.35.6 across share/bloody/os/*.nix
#   4. Rapid switch -> switch -> rollback -> boot -> gc chaos cycle
#   5. Negative/escape checks across bloody-switch, bloody-init, bloody-nix-{eval,hash}
#
# Usage: ./tests/os/run.sh [--target wsl-x86_64|wsl-x86_64-dev] [--skip-rebuild] [--prebuilt-dir DIR]

CALLER_PWD="$PWD"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

TARGET="wsl-x86_64"
SKIP_REBUILD=0
PREBUILT_DIR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET="$2"; shift 2 ;;
    --skip-rebuild) SKIP_REBUILD=1; shift ;;
    --prebuilt-dir)
      if [[ "$2" == /* ]]; then PREBUILT_DIR="$2"; else PREBUILT_DIR="$CALLER_PWD/$2"; fi
      shift 2
      ;;
    *) echo "error: unknown flag '$1'" >&2; exit 1 ;;
  esac
done

case "$TARGET" in
  wsl-x86_64) SUM_FILE="SHA256SUMS.wsl"; ARCHIVE_NAME="bloodyos-wsl-x86_64.tar.gz" ;;
  wsl-x86_64-dev) SUM_FILE="SHA256SUMS.wsl-dev"; ARCHIVE_NAME="bloodyos-wsl-x86_64-dev.tar.gz" ;;
  *) echo "error: unsupported target '$TARGET'" >&2; exit 1 ;;
esac

WORK="$(mktemp -d "${TMPDIR:-/tmp}/bnix-os-e2e-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

if [[ "$SKIP_REBUILD" -eq 0 ]]; then
  echo "==> 1. Double-build determinism check ($TARGET)"
  if [[ -n "$PREBUILT_DIR" ]]; then
    ./scripts/build_rootfs.sh --target "$TARGET" --prebuilt-dir "$PREBUILT_DIR" --out "$WORK/out1" >/dev/null
    ./scripts/build_rootfs.sh --target "$TARGET" --prebuilt-dir "$PREBUILT_DIR" --out "$WORK/out2" >/dev/null
  else
    ./scripts/build_rootfs.sh --target "$TARGET" --out "$WORK/out1" >/dev/null
    ./scripts/build_rootfs.sh --target "$TARGET" --out "$WORK/out2" >/dev/null
  fi
  H1="$(awk '{print $1}' "$WORK/out1/$SUM_FILE")"
  H2="$(awk '{print $1}' "$WORK/out2/$SUM_FILE")"
  test "$H1" = "$H2" || { echo "FAIL: non-deterministic rootfs tarball: $H1 vs $H2" >&2; exit 1; }
  echo "ok: reproducible $TARGET sha256=$H1"
  ARCHIVE="$WORK/out1/$ARCHIVE_NAME"
else
  ARCHIVE="$ROOT_DIR/dist/os/$ARCHIVE_NAME"
  test -f "$ARCHIVE" || { echo "error: $ARCHIVE missing; run without --skip-rebuild" >&2; exit 1; }
fi

echo "==> 2. Archive symlink & permission audit"
LIST="$(tar -tvzf "$ARCHIVE")"
BAD_LINKS="$(printf '%s\n' "$LIST" | grep -E ' -> .*/tmp/' || true)"
test -z "$BAD_LINKS" || { echo "FAIL: /tmp symlink leak: $BAD_LINKS" >&2; exit 1; }
grep -E '\./nix/store/[0-9a-z]{32}-bloodyos-system-0\.1/etc/(hostname|wsl\.conf|passwd|group)( link to .*)?$' <<< "$LIST" | grep -qvE '^[-h]rw-r--r--' && { echo "FAIL: bad /etc mode" >&2; exit 1; } || true
grep -qE '^[-h]rw-r--r--.*\./nix/store/[0-9a-z]{32}-bloodyos-system-0\.1/etc/hostname( link to .*)?$' <<< "$LIST" || { echo "FAIL: missing hashed gen1 /etc/hostname" >&2; exit 1; }
grep -qE '^([-h]rw-r--r--|lrwxrwxrwx).*\./etc/bloody/services\.tsv( -> .*)?$' <<< "$LIST" || { echo "FAIL: services.tsv missing or bad mode" >&2; exit 1; }
grep -qE '^[-h]rw-r--r--.*\./nix/store/[0-9a-z]{32}-bloodyos-system-0\.1/etc/bloody/services\.tsv( link to .*)?$' <<< "$LIST" || { echo "FAIL: gen1 services.tsv not 0644" >&2; exit 1; }
echo "ok: zero symlink leaks, store /etc + services.tsv are 0644"

EX="$WORK/rootfs"
mkdir -p "$EX"
tar -xzpf "$ARCHIVE" -C "$EX"

echo "==> 3. Zero runtime *.nix in rootfs + repo os/*.nix parity vs nix 2.35.6"
NIX_COUNT="$(find "$EX" -name '*.nix' | wc -l)"
if [[ "$NIX_COUNT" -ne 0 ]]; then
  echo "FAIL: found $NIX_COUNT runtime *.nix file(s) inside BloodyOS rootfs" >&2
  find "$EX" -name '*.nix' >&2
  exit 1
fi
echo "ok: 0 runtime *.nix files inside BloodyOS rootfs"
if command -v nix >/dev/null 2>&1; then
  for f in modules/default.nix pkgs/default.nix targets/qemu-x86_64/config.nix targets/wsl-x86_64/config.nix; do
    diff -u <(nix eval --json --file "tests/os/fixtures/$f") <("$EX/bin/bloody-nix-eval" --json --file "tests/os/fixtures/$f")
  done
  echo "ok: 4/4 repo tests/os/fixtures/*.nix exact match vs nix 2.35.6"
else
  echo "skip: nix not installed"
fi

echo "==> 4. Chaos switch/rollback/boot/gc cycle"
SW="$EX/bin/bloody-switch"
P="$WORK/p/system"
C="$WORK/run/current-system"
B="$WORK/run/booted-system"
E="$WORK/etc"
mkdir -p "$WORK/run"
for n in 1 2 3; do
  "$SW" init-etc "$WORK/sys-$n" "chaos-$n" >/dev/null
done
"$SW" switch --profile "$P" --current "$C" --etc "$E" "$WORK/sys-1" >/dev/null
ln -sfn "$WORK/sys-1" "$B"
"$SW" switch --profile "$P" --current "$C" --etc "$E" "$WORK/sys-2" >/dev/null
test "$(cat "$E/hostname")" = "chaos-2"
"$SW" switch --profile "$P" --current "$C" --etc "$E" "$WORK/sys-3" >/dev/null
test "$(cat "$E/hostname")" = "chaos-3"
"$SW" rollback --profile "$P" --current "$C" --etc "$E" >/dev/null
test "$(cat "$E/hostname")" = "chaos-2"
"$SW" rollback --profile "$P" --current "$C" --etc "$E" >/dev/null
test "$(cat "$E/hostname")" = "chaos-1"
"$SW" boot --profile "$P" "$WORK/sys-3" >/dev/null
test "$(cat "$E/hostname")" = "chaos-1"
"$SW" gc --profile "$P" --booted "$B" --keep 1 >/dev/null
GENS="$("$SW" list-generations --profile "$P")"
echo "$GENS" | grep -q "^1 -> " || { echo "FAIL: booted gen 1 lost during GC: $GENS" >&2; exit 1; }
echo "$GENS" | grep -q "^3 (current) -> " || { echo "FAIL: active gen 3 lost during GC: $GENS" >&2; exit 1; }
echo "ok: chaos cycle passed (booted gen 1 + active gen 3 preserved)"

echo "==> 5. Negative / sandbox escape checks"
! "$SW" rollback --profile "$WORK/empty/system" --current "$WORK/empty/cur" --etc "$WORK/empty/etc" 2>/dev/null
! "$SW" gc --keep nope --profile "$P" 2>/dev/null
printf 'bad\t/bin/true\tinvalid-policy\t1\n' > "$WORK/bad.tsv"
! "$EX/sbin/bloody-init" --check "$WORK/bad.tsv" 2>/dev/null
! "$EX/bin/bloody-nix-eval" --expr '1 / 0' 2>/dev/null
! "$EX/bin/bloody-nix-hash" file "$WORK/does-not-exist" 2>/dev/null
printf 'probe\t/bin/sh -c true\ton-failure\t2\n' > "$WORK/ok.tsv"
"$EX/sbin/bloody-init" --run "$WORK/ok.tsv" | grep -q "ServiceState.Stopped"
"$EX/sbin/bloody-init" --ctl-serve "$WORK/init.sock" "$WORK/ok.tsv" --max-requests 3 &
INIT_PID=$!
for _ in $(seq 1 30); do test -S "$WORK/init.sock" && break; sleep 0.05; done
"$EX/sbin/bloody-init" --ctl-ping "$WORK/init.sock" | grep -q "^PONG$"
"$EX/sbin/bloody-init" --ctl-reload "$WORK/init.sock" "probe" | grep -q "^OK 1 reloaded$"
RELOAD_OUT="$("$SW" rebuild --store "$WORK/rs" --profile "$WORK/rp/system" --current "$WORK/rcur" --etc "$WORK/retc" --native wsl-x86_64 --hostname reload-host --reload "$WORK/init.sock")"
grep -q "^reloaded: OK " <<< "$RELOAD_OUT" || { echo "FAIL: rebuild --reload failed: $RELOAD_OUT" >&2; exit 1; }
wait "$INIT_PID"
echo "ok: all negative, supervisor, and live rebuild--reload IPC checks passed"

echo "==> 6. Isolated chroot self-containment check"
run_chroot_probe() {
  local label="$1"
  shift
  local out rc=0
  out="$("$@" 2>&1)" || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    echo "FAIL: chroot probe '$label' exited $rc" >&2
    [[ -n "$out" ]] && printf '%s\n' "$out" >&2
    exit "$rc"
  fi
}
if command -v unshare >/dev/null 2>&1 && command -v chroot >/dev/null 2>&1 && unshare -rmU /bin/true 2>/dev/null; then
  test -e "$EX/bin/sh" || { echo "FAIL: /bin/sh missing from rootfs" >&2; exit 1; }
  test -d "$EX/mnt" || { echo "FAIL: /mnt missing from rootfs" >&2; exit 1; }
  test -L "$EX/etc/fstab" || { echo "FAIL: /etc/fstab symlink missing from rootfs" >&2; exit 1; }
  run_chroot_probe "etc files" unshare -rU chroot "$EX" /bin/sh -c 'test -f /etc/fstab && test -f /etc/nsswitch.conf && test -f /etc/profile'
  run_chroot_probe "wsl.conf mountFsTab" unshare -rU chroot "$EX" /bin/sh -c 'while IFS= read -r l; do [ "$l" = "mountFsTab = false" ] && exit 0; done < /etc/wsl.conf; exit 1'
  run_chroot_probe "wsl.conf generateResolvConf" unshare -rU chroot "$EX" /bin/sh -c 'while IFS= read -r l; do [ "$l" = "generateResolvConf = true" ] && exit 0; done < /etc/wsl.conf; exit 1'
  test "$(stat -c '%a' "$EX/tmp")" = "1777" || { echo "FAIL: /tmp mode is not 1777" >&2; exit 1; }
  unshare -rU chroot "$EX" /bin/sh -c 'echo chroot-sh-ok' | grep -q '^chroot-sh-ok$' || { echo "FAIL: chroot /bin/sh echo probe" >&2; exit 1; }
  if [[ -x "$EX/bin/mount" ]]; then
    run_chroot_probe "mount --version" unshare -rU chroot "$EX" /bin/mount --version
  fi
  if [[ -x "$EX/bin/ls" ]]; then
    run_chroot_probe "ls /bin" unshare -rU chroot "$EX" /bin/ls /bin
  fi
  for tool in grep sed find xargs curl xz zstd diff cmp patch jq less nano; do
    if [[ -x "$EX/bin/$tool" ]]; then
      run_chroot_probe "$tool --version" unshare -rU chroot "$EX" "/bin/$tool" --version
    fi
  done
  applet_count=0
  for applet in $(unshare -rU chroot "$EX" /bin/bloody-coreutils --list-applets); do
    test -L "$EX/bin/$applet" || { echo "FAIL: /bin/$applet is not a symlink" >&2; exit 1; }
    test "$(readlink "$EX/bin/$applet")" = "bloody-coreutils" || { echo "FAIL: /bin/$applet does not point to bloody-coreutils" >&2; exit 1; }
    applet_count=$((applet_count + 1))
  done
  test "$applet_count" -ge 52 || { echo "FAIL: expected >= 52 bloody-coreutils applets, got $applet_count" >&2; exit 1; }
  unshare -rU chroot "$EX" /bin/sh -eu -c '
    mkdir -p /tmp/cu-arch-src/sub /tmp/cu-arch-dst
    printf "bloody-tar-payload\n" > /tmp/cu-arch-src/hello.txt
    printf "nested-entry\n" > /tmp/cu-arch-src/sub/nested.txt
    /bin/tar -czf /tmp/cu-arch.tar.gz -C /tmp/cu-arch-src .
    /bin/tar -tzf /tmp/cu-arch.tar.gz | grep -q "^hello\.txt$"
    /bin/tar -tzf /tmp/cu-arch.tar.gz | grep -q "^sub/nested\.txt$"
    /bin/tar -xzf /tmp/cu-arch.tar.gz -C /tmp/cu-arch-dst
    test "$(cat /tmp/cu-arch-dst/hello.txt)" = "bloody-tar-payload"
    test "$(cat /tmp/cu-arch-dst/sub/nested.txt)" = "nested-entry"
    /bin/gzip -c /tmp/cu-arch-src/hello.txt > /tmp/cu-hello.txt.gz
    test "$(/bin/gunzip -c /tmp/cu-hello.txt.gz)" = "bloody-tar-payload"
    test "$(/bin/zcat /tmp/cu-hello.txt.gz)" = "bloody-tar-payload"
    /bin/xz -c /tmp/cu-arch-src/hello.txt > /tmp/cu-hello.txt.xz
    test "$(/bin/xzcat /tmp/cu-hello.txt.xz)" = "bloody-tar-payload"
    /bin/zstd -c /tmp/cu-arch-src/hello.txt > /tmp/cu-hello.txt.zst
    test "$(/bin/zstdcat /tmp/cu-hello.txt.zst)" = "bloody-tar-payload"
    /bin/find /tmp/cu-arch-src -type f -name "*.txt" | grep -q "nested\.txt$"
    /bin/diff -u /tmp/cu-arch-src/hello.txt /tmp/cu-arch-dst/hello.txt
    ! /bin/diff -q /tmp/cu-arch-src/hello.txt /tmp/cu-arch-src/sub/nested.txt >/dev/null
    test "$(/bin/sed "s/payload/blood/" /tmp/cu-arch-src/hello.txt)" = "bloody-tar-blood"
    /bin/cmp -s /tmp/cu-arch-src/hello.txt /tmp/cu-arch-dst/hello.txt
    ! /bin/cmp -s /tmp/cu-arch-src/hello.txt /tmp/cu-arch-src/sub/nested.txt
    test "$(printf "alpha beta\n" | /bin/xargs -n 1 /bin/echo)" = "alpha
beta"
    /bin/mkdir -p /tmp/cu-rd/a/b
    (cd /tmp && /bin/rmdir -p cu-rd/a/b)
    test ! -e /tmp/cu-rd
    test "$(/bin/realpath /etc/hostname)" = "$(/bin/readlink /etc/hostname)"
    rm -rf /tmp/cu-arch-src /tmp/cu-arch-dst /tmp/cu-arch.tar.gz /tmp/cu-hello.txt.gz /tmp/cu-hello.txt.xz /tmp/cu-hello.txt.zst
  '
  if [[ -x "$EX/bin/awk" ]]; then
    run_chroot_probe "awk" unshare -rU chroot "$EX" /bin/awk 'BEGIN { exit 0 }'
  fi
  if [[ -x "$EX/bin/openssl" ]]; then
    run_chroot_probe "openssl version" unshare -rU chroot "$EX" /bin/openssl version
  fi
  if [[ -x "$EX/bin/bzip2" ]]; then
    run_chroot_probe "bzip2 --help" unshare -rU chroot "$EX" /bin/bzip2 --help
  fi
  if [[ -x "$EX/bin/which" ]]; then
    run_chroot_probe "which sh" unshare -rU chroot "$EX" /bin/sh -c 'PATH=/bin:/sbin exec /bin/which sh'
  fi
  if [[ -x "$EX/bin/free" ]]; then
    run_chroot_probe "free --version" unshare -rU chroot "$EX" /bin/free --version
  fi
  if [[ -x "$EX/bin/ip" ]]; then
    run_chroot_probe "ip -V" unshare -rU chroot "$EX" /bin/ip -V
  fi
  if [[ -f "$EX/etc/ssl/certs/ca-bundle.crt" ]]; then
    run_chroot_probe "SSL_CERT_FILE in /etc/profile" unshare -rU chroot "$EX" /bin/grep -q '^export SSL_CERT_FILE=' /etc/profile
  fi
  run_chroot_probe "bloody-nix-hash --version" unshare -rU chroot "$EX" /bin/bloody-nix-hash --version
  run_chroot_probe "bloody-nix-eval pure expr" unshare -rU chroot "$EX" /bin/bloody-nix-eval --json --expr "1 + 2"
  run_chroot_probe "bloody-nix-store --version" unshare -rU chroot "$EX" /bin/bloody-nix-store --version
  run_chroot_probe "bloody-coreutils --version" unshare -rU chroot "$EX" /bin/bloody-coreutils --version
  unshare -rU chroot "$EX" /bin/bloody-coreutils sha256sum /etc/hostname | grep -q '^[0-9a-f]\{64\}  /etc/hostname$' || { echo "FAIL: bloody-coreutils sha256sum" >&2; exit 1; }
  unshare -rU chroot "$EX" /bin/bloody-coreutils grep bloodyos /etc/hostname | grep -q '^bloodyos$' || { echo "FAIL: bloody-coreutils grep" >&2; exit 1; }
  unshare -rU chroot "$EX" /bin/bloody-coreutils uname -m | grep -q '^x86_64$' || { echo "FAIL: bloody-coreutils uname" >&2; exit 1; }
  unshare -rU chroot "$EX" /bin/bloody-coreutils id | grep -q '^uid=' || { echo "FAIL: bloody-coreutils id" >&2; exit 1; }
  unshare -rU chroot "$EX" /bin/bloody-coreutils stat /etc/hostname | grep -q 'kind=symlink' || { echo "FAIL: bloody-coreutils stat" >&2; exit 1; }
  unshare -rU chroot "$EX" /bin/bloody-coreutils seq 1 3 | grep -q '^2$' || { echo "FAIL: bloody-coreutils seq" >&2; exit 1; }
  unshare -rU chroot "$EX" /bin/bloody-coreutils cut -d : -f 1 /etc/passwd | grep -q '^bloody$' || { echo "FAIL: bloody-coreutils cut" >&2; exit 1; }
  unshare -rU chroot "$EX" /bin/bloody-switch list-generations --profile /nix/var/nix/profiles/system | grep -q '^1 (current) -> ' || { echo "FAIL: bloody-switch list-generations" >&2; exit 1; }
  run_chroot_probe "bloody-init --check" unshare -rU chroot "$EX" /sbin/bloody-init --check /etc/bloody/services.tsv
  unshare -rU chroot "$EX" /sbin/bloody-init --stage1 --dry-run | grep -q '^/bin/mount -t proc -o nosuid,nodev,noexec proc /proc$' || { echo "FAIL: bloody-init --stage1 --dry-run proc mount" >&2; exit 1; }
  unshare -rU chroot "$EX" /sbin/bloody-init --stage1 --dry-run | grep -q '^exec /bin/sh -i$' || { echo "FAIL: bloody-init --stage1 --dry-run handoff" >&2; exit 1; }
  touch "$EX/dev/null"
  if [[ -x "$EX/bin/ssh" ]]; then
    run_chroot_probe "ssh -V" unshare -rmU bash -c "mount --bind /dev/null '$EX/dev/null' && chroot '$EX' /bin/ssh -V"
  fi
  if [[ -x "$EX/bin/ps" ]]; then
    run_chroot_probe "ps --version" unshare -rmU bash -c "mount --rbind /proc '$EX/proc' && chroot '$EX' /bin/ps --version"
  fi
  unshare -rmU bash -c "mount --bind /dev/null '$EX/dev/null' && chroot '$EX' /sbin/bloody-init --run /etc/bloody/services.tsv" | grep -q 'ServiceState.Stopped' || { echo "FAIL: bloody-init --run" >&2; exit 1; }
  rm -f "$EX/dev/null"
  if [[ "$TARGET" == "wsl-x86_64-dev" ]]; then
    echo "==> 6b. Antigravity-on-BloodyOS dev runtime closure checks"
    test -d "$EX/mnt/c" || { echo "FAIL: /mnt/c missing in wsl-x86_64-dev" >&2; exit 1; }
    test -L "$EX/usr/bin/env" || { echo "FAIL: /usr/bin/env symlink missing" >&2; exit 1; }
    touch "$EX/dev/null"
    run_chroot_probe "/usr/bin/env" unshare -rmU bash -c "mount --bind /dev/null '$EX/dev/null' && chroot '$EX' /usr/bin/env /bin/sh -c 'echo env-ok'"
    run_chroot_probe "glibc FHS loader + 6 libs" unshare -rU chroot "$EX" /bin/sh -eu -c '
      test -e /lib64/ld-linux-x86-64.so.2
      for l in libresolv.so.2 libpthread.so.0 libm.so.6 libdl.so.2 librt.so.1 libc.so.6; do
        test -e "/lib/$l" || { echo "missing /lib/$l" >&2; exit 1; }
      done
    '
    for dtool in bash node python3; do
      if [[ -x "$EX/bin/$dtool" ]]; then
        run_chroot_probe "$dtool --version" unshare -rU chroot "$EX" "/bin/$dtool" --version
      fi
    done
    if [[ -x "$EX/bin/git" ]]; then
      run_chroot_probe "git --version" unshare -rmU bash -c "mount --bind /dev/null '$EX/dev/null' && chroot '$EX' /bin/git --version"
    fi
    rm -f "$EX/dev/null"
    if [[ -x "$EX/bin/python3" ]]; then
      run_chroot_probe "python3 stdlib" unshare -rU chroot "$EX" /bin/python3 -c 'import json, os, sys; assert sys.version_info[0] == 3; print("py-ok")'
    fi
    if [[ -x "$EX/bin/node" ]]; then
      run_chroot_probe "node eval" unshare -rU chroot "$EX" /bin/node -e 'console.log("node-ok")'
    fi
    echo "ok: wsl-x86_64-dev Antigravity runtime closure verified"
  fi
  unshare -rU chroot "$EX" /bin/sh -eu -c '
    test -f /share/bloody/os/config.json
    test -f /share/bloody/os/bloody.lock
    test -f /share/bloody/os/packages.json
    test -f /share/bloody/os/config.blood
    bloody-switch rebuild --dry-run --json /share/bloody/os/config.json | grep -q "^dry-run: /nix/store/.*-bloodyos-system-0.1 "
    bloody-switch rebuild --dry-run --native wsl-x86_64 | grep -q "^dry-run: /nix/store/.*-bloodyos-system-0.1 "
    cp /share/bloody/os/config.json /tmp/cfg.json
    bloody-switch rebuild --store /tmp/s --profile /tmp/p/system --current /tmp/cur --etc /tmp/etc --json /tmp/cfg.json | grep -q "^rebuilt and switched to generation 1 "
    bloody-switch rebuild --store /tmp/s --profile /tmp/p/system --current /tmp/cur --etc /tmp/etc --native wsl-x86_64 | grep -q "^unchanged (generation 1): "
    test "$(cat /tmp/etc/hostname)" = "bloodyos"
    sed -i "s/\"bloodyos\"/\"bloodyos-v2\"/" /tmp/cfg.json
    bloody-switch rebuild --store /tmp/s --profile /tmp/p/system --current /tmp/cur --etc /tmp/etc --json /tmp/cfg.json | grep -q "reload=network"
    test "$(cat /tmp/etc/hostname)" = "bloodyos-v2"
    bloody-switch rebuild --store /tmp/s --profile /tmp/p/system --current /tmp/cur --etc /tmp/etc --native wsl-x86_64 --hostname bloodyos-v3 | grep -q "reload=network"
    test "$(cat /tmp/etc/hostname)" = "bloodyos-v3"
    G1="$(readlink /tmp/p/system-1-link)"
    G3="$(readlink /tmp/p/system-3-link)"
    bloody-switch diff "$G1" "$G3" | grep -q "^~ /etc/hostname$"
    bloody-switch diff "$G1" "$G3" | grep -q "^reload: network"
    bloody-switch rebuild --store /tmp/s --profile /tmp/p/system --current /tmp/cur --etc /tmp/etc --json /share/bloody/os/config.json | grep -q "reload=network"
    test "$(cat /tmp/etc/hostname)" = "bloodyos"
    bloody-switch rollback --profile /tmp/p/system --current /tmp/cur --etc /tmp/etc | grep -q "^rolled back to generation 3$"
    bloody-switch gc --profile /tmp/p/system --keep 1 >/dev/null
    rm -rf /tmp/s /tmp/p /tmp/cur /tmp/etc /tmp/cfg.json
  '
  echo "ok: self-contained chroot passed (/bin/sh + tools + curl/ip/CA + rebuild mutation/rollback/gc)"
else
  echo "skip: unshare -rmU chroot unavailable in this environment"
fi
echo "ok: Phase G OS E2E suite passed"
