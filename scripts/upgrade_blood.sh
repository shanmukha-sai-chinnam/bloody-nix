#!/usr/bin/env bash
set -euo pipefail

# Checks for (and optionally installs) newer Blood releases from anomalyco/blood.
# Usage:
#   ./scripts/upgrade_blood.sh           # check only (default)
#   ./scripts/upgrade_blood.sh --check   # check only
#   ./scripts/upgrade_blood.sh --apply   # download, verify SHA-256, install latest release

MODE="check"
TARGET_VER=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --check) MODE="check"; shift ;;
    --apply) MODE="apply"; shift ;;
    --version) TARGET_VER="$2"; shift 2 ;;
    --help|-h)
      echo "usage: ./scripts/upgrade_blood.sh [--check | --apply [--version vX.Y.Z]]"
      exit 0
      ;;
    *)
      echo "error: unknown flag '$1'" >&2
      exit 1
      ;;
  esac
done

if [[ -d "$HOME/.blood/bin" ]]; then
  export PATH="$HOME/.blood/bin:$PATH"
fi

CURRENT="$(blood --version 2>/dev/null | awk '{print $2}' || echo 'none')"
echo "installed: blood $CURRENT"

RELEASE_JSON="$(curl -fsSL https://api.github.com/repos/anomalyco/blood/releases/latest)"
LATEST_TAG="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])' <<<"$RELEASE_JSON")"
LATEST_VER="${LATEST_TAG#v}"
echo "latest:    blood $LATEST_VER ($LATEST_TAG)"

if [[ "$MODE" == "check" ]]; then
  if [[ "$CURRENT" == "$LATEST_VER" ]]; then
    echo "status: up-to-date"
  else
    echo "status: update-available ($CURRENT -> $LATEST_VER)"
    echo "run: ./scripts/upgrade_blood.sh --apply"
  fi
  exit 0
fi

TAG="${TARGET_VER:-$LATEST_TAG}"
VER="${TAG#v}"
ARCHIVE="blood-${VER}-linux-x86_64.tar.gz"
URL="https://github.com/anomalyco/blood/releases/download/${TAG}/${ARCHIVE}"

if [[ "$CURRENT" == "$VER" ]]; then
  echo "already on blood $VER"
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "==> downloading $URL"
curl -fsSL "$URL" -o "$TMP/$ARCHIVE"
SHA256="$(sha256sum "$TMP/$ARCHIVE" | awk '{print $1}')"
echo "sha256: $SHA256"

# Verify against GitHub release digest if published.
EXPECTED_DIGEST="$(python3 - "$RELEASE_JSON" "$ARCHIVE" <<'PY'
import json, sys
rel = json.loads(sys.argv[1])
name = sys.argv[2]
for a in rel.get("assets", []):
    if a.get("name") == name and a.get("digest", "").startswith("sha256:"):
        print(a["digest"].split(":", 1)[1])
        break
PY
)"
if [[ -n "$EXPECTED_DIGEST" ]]; then
  [[ "$SHA256" == "$EXPECTED_DIGEST" ]] || { echo "error: SHA-256 mismatch (expected $EXPECTED_DIGEST, got $SHA256)" >&2; exit 1; }
  echo "sha256 verified against GitHub release digest"
fi

DEST="$HOME/.blood/toolchains/$TAG"
mkdir -p "$DEST" "$HOME/.blood/bin"
tar -xzf "$TMP/$ARCHIVE" -C "$DEST"
ln -sfn "../toolchains/$TAG/blood" "$HOME/.blood/bin/blood"
ln -sfn "../toolchains/$TAG/blood-dev" "$HOME/.blood/bin/blood-dev"

echo "installed: $(blood --version)"
echo "next steps:"
echo "  1. Update BLOOD_VERSION / BLOOD_SHA256 ($SHA256) in .github/workflows/ci.yml"
echo "  2. Run applicable 'blood rewrite --pass ... --allow-dirty' passes"
echo "  3. Run './scripts/check.sh --sanitizers'"
echo "  4. Update AGENTS.md / README.md / docs/ version references"
