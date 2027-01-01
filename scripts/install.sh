#!/bin/sh
set -eu

# Single-user standalone Linux x86_64 installer for bloody-nix (zero C++ nix or nixpkgs).
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/shanmukha-sai-chinnam/bloody-nix/main/scripts/install.sh | sh
#   ./scripts/install.sh [--version TAG] [--prefix DIR] [--local-dir DIR]
#
# Verifies SHA256SUMS before installing binaries into <prefix>/bin (default: ~/.local/bin).

REPO="shanmukha-sai-chinnam/bloody-nix"
VERSION="${BLOODY_NIX_VERSION:-latest}"
PREFIX="${BLOODY_NIX_PREFIX:-$HOME/.local}"
LOCAL_DIR=""

while [ $# -gt 0 ]; do
  case "$1" in
    --version) VERSION="$2"; shift 2 ;;
    --prefix) PREFIX="$2"; shift 2 ;;
    --local-dir) LOCAL_DIR="$2"; shift 2 ;;
    --help|-h)
      printf 'usage: install.sh [--version TAG] [--prefix DIR] [--local-dir DIR]\n'
      exit 0
      ;;
    *)
      printf 'error: unknown flag %s\n' "$1" >&2
      exit 1
      ;;
  esac
done

OS="$(uname -s)"
ARCH="$(uname -m)"
if [ "$OS" != "Linux" ] || [ "$ARCH" != "x86_64" ]; then
  printf 'error: unsupported platform %s/%s (bloody-nix targets Linux x86_64 only)\n' "$OS" "$ARCH" >&2
  exit 1
fi

command -v sha256sum >/dev/null 2>&1 || { printf 'error: sha256sum required\n' >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/bloody-install-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

BINS="bloody-nix-hash bloody-nix-eval bloody-nix-store bloody-switch bloody-init bloody-coreutils"

if [ -n "$LOCAL_DIR" ]; then
  SRC_DIR="$LOCAL_DIR"
else
  command -v curl >/dev/null 2>&1 || { printf 'error: curl required\n' >&2; exit 1; }
  if [ "$VERSION" = "latest" ]; then
    BASE_URL="https://github.com/$REPO/releases/latest/download"
  else
    BASE_URL="https://github.com/$REPO/releases/download/$VERSION"
  fi
  SRC_DIR="$WORK/dl"
  mkdir -p "$SRC_DIR"
  printf '==> downloading SHA256SUMS from %s\n' "$BASE_URL"
  curl -fsSL "$BASE_URL/SHA256SUMS" -o "$SRC_DIR/SHA256SUMS"
  for b in $BINS; do
    if grep -q "[[:space:]]$b\$" "$SRC_DIR/SHA256SUMS"; then
      printf '==> downloading %s\n' "$b"
      curl -fsSL "$BASE_URL/$b" -o "$SRC_DIR/$b"
    fi
  done
fi

if [ -f "$SRC_DIR/SHA256SUMS" ]; then
  printf '==> verifying SHA-256 checksums\n'
  (
    cd "$SRC_DIR"
    for b in $BINS; do
      if [ -f "$b" ] && grep -q "[[:space:]]$b\$" SHA256SUMS; then
        grep "[[:space:]]$b\$" SHA256SUMS | sha256sum -c -
      fi
    done
  )
else
  printf 'error: SHA256SUMS missing in %s\n' "$SRC_DIR" >&2
  exit 1
fi

DEST_BIN="$PREFIX/bin"
mkdir -p "$DEST_BIN"
installed=0
for b in $BINS; do
  if [ -f "$SRC_DIR/$b" ]; then
    cp "$SRC_DIR/$b" "$DEST_BIN/$b"
    chmod 0755 "$DEST_BIN/$b"
    installed=$((installed + 1))
  fi
done

if [ "$installed" -eq 0 ]; then
  printf 'error: no bloody-nix binaries found in %s\n' "$SRC_DIR" >&2
  exit 1
fi

printf 'ok: installed %d binary(ies) to %s\n' "$installed" "$DEST_BIN"
case ":${PATH:-}:" in
  *":$DEST_BIN:"*) ;;
  *) printf 'note: add %s to your PATH (export PATH="%s:$PATH")\n' "$DEST_BIN" "$DEST_BIN" ;;
esac
