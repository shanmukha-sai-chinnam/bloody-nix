#!/usr/bin/env bash
set -euo pipefail

# Build release CLIs into dist/release/ and emit SHA256SUMS + CycloneDX 1.5 SBOM.
# Usage: ./scripts/release_artifacts.sh [--prebuilt-dir DIR] [OUT_DIR]

CALLER_PWD="$PWD"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

PREBUILT_DIR=""
OUT_DIR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --prebuilt-dir)
      [[ $# -ge 2 ]] || { echo "error: --prebuilt-dir requires a path" >&2; exit 1; }
      if [[ "$2" == /* ]]; then PREBUILT_DIR="$2"; else PREBUILT_DIR="$CALLER_PWD/$2"; fi
      shift 2
      ;;
    --help|-h)
      echo "usage: ./scripts/release_artifacts.sh [--prebuilt-dir DIR] [OUT_DIR]"
      exit 0
      ;;
    *)
      OUT_DIR="$1"
      shift
      ;;
  esac
done

OUT_DIR="${OUT_DIR:-$ROOT_DIR/dist/release}"
mkdir -p "$OUT_DIR"

command -v python3 >/dev/null 2>&1 || { echo "error: python3 not found on PATH" >&2; exit 1; }
if [[ -z "$PREBUILT_DIR" ]]; then
  command -v blood >/dev/null 2>&1 || { echo "error: blood not found on PATH" >&2; exit 1; }
fi

TARGETS=(
  "bloody_nix_hash.main:bloody-nix-hash"
  "bloody_nix_eval.main:bloody-nix-eval"
  "bloody_nix_store.main:bloody-nix-store"
  "bloody_switch.main:bloody-switch"
  "bloody_init.main:bloody-init"
  "bloody_coreutils.main:bloody-coreutils"
)

for entry in "${TARGETS[@]}"; do
  target="${entry%%:*}"
  bin="${entry##*:}"
  if [[ -n "$PREBUILT_DIR" ]]; then
    test -x "$PREBUILT_DIR/$bin" || { echo "error: missing prebuilt binary $PREBUILT_DIR/$bin" >&2; exit 1; }
    echo "==> copying prebuilt $bin from $PREBUILT_DIR"
    cp "$PREBUILT_DIR/$bin" "$OUT_DIR/$bin"
    chmod 0755 "$OUT_DIR/$bin"
  else
    echo "==> building $bin ($target --release)"
    blood build "$target" --release -o "$OUT_DIR/$bin"
  fi
done

(
  cd "$OUT_DIR"
  sha256sum bloody-nix-hash bloody-nix-eval bloody-nix-store bloody-switch bloody-init bloody-coreutils > SHA256SUMS
  sha256sum -c SHA256SUMS
)

python3 -B - "$OUT_DIR" "$ROOT_DIR" <<'PY'
import datetime, hashlib, json, pathlib, re, subprocess, sys

out_dir = pathlib.Path(sys.argv[1])
root = pathlib.Path(sys.argv[2])

git_sha = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
blood_ver = subprocess.check_output(["blood", "--version"], cwd=root, text=True).strip()

ci_text = (root / ".github/workflows/ci.yml").read_text(encoding="utf-8")
m_ver = re.search(r"^\s*BLOOD_VERSION:\s*(\S+)", ci_text, re.M)
m_sha = re.search(r"^\s*BLOOD_SHA256:\s*([0-9a-f]{64})", ci_text, re.M)
ci_blood_ver = m_ver.group(1) if m_ver else "unknown"
ci_blood_sha = m_sha.group(1) if m_sha else ""

lock_text = (root / "package.lock").read_text(encoding="utf-8")
deps = []
for block in re.findall(r"LockedDep\s*\{([^}]*)\}", lock_text, re.S):
    def field(name: str) -> str:
        m = re.search(rf'\b{name}:\s*"([^"]*)"', block)
        return m.group(1) if m else ""
    name = field("name")
    if name:
        h = field("hash")
        deps.append({
            "type": "library",
            "name": name,
            "version": field("version"),
            "properties": [
                {"name": "blood:url", "value": field("url")},
                {"name": "blood:ref", "value": field("ref")},
                {"name": "blood:commit", "value": field("commit")},
                {"name": "blood:path", "value": field("path")},
                {"name": "blood:hash", "value": h},
            ],
        })

components = [
    {
        "type": "application",
        "name": "blood-toolchain",
        "version": ci_blood_ver,
        "description": blood_ver,
        **({"hashes": [{"alg": "SHA-256", "content": ci_blood_sha}]} if ci_blood_sha else {}),
    },
    *deps,
]

for name in ("bloody-nix-hash", "bloody-nix-eval", "bloody-nix-store", "bloody-switch", "bloody-init", "bloody-coreutils"):
    p = out_dir / name
    digest = hashlib.sha256(p.read_bytes()).hexdigest()
    components.append({
        "type": "application",
        "name": name,
        "version": git_sha[:12],
        "hashes": [{"alg": "SHA-256", "content": digest}],
        "properties": [{"name": "artifact:bytes", "value": str(p.stat().st_size)}],
    })

sbom = {
    "bomFormat": "CycloneDX",
    "specVersion": "1.5",
    "version": 1,
    "metadata": {
        "timestamp": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "component": {
            "type": "application",
            "name": "bloody-nix",
            "version": git_sha[:12],
            "properties": [{"name": "git:commit", "value": git_sha}],
        },
    },
    "components": components,
}

sbom_path = out_dir / "sbom.cdx.json"
sbom_path.write_text(json.dumps(sbom, indent=2) + "\n", encoding="utf-8")
print(f"ok: wrote {sbom_path} ({len(components)} components)")
PY
