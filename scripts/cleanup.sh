#!/usr/bin/env bash
set -euo pipefail

# Reclaim local build/temp buildup without touching git-tracked sources or upstream/.
# Usage:
#   ./scripts/cleanup.sh                    # dry-run (shows what would be removed)
#   ./scripts/cleanup.sh --apply            # remove local caches/dist/pycache/bloody-nix tmp dirs
#   ./scripts/cleanup.sh --apply --old-toolchains  # also prune old ~/.blood/toolchains/* (keeps active)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APPLY=0
PRUNE_TOOLCHAINS=0

for arg in "$@"; do
  case "$arg" in
    --apply) APPLY=1 ;;
    --dry-run) APPLY=0 ;;
    --old-toolchains) PRUNE_TOOLCHAINS=1 ;;
    --help|-h)
      sed -n '4,8p' "$0" | sed 's/^# \?//'
      exit 0
      ;;
    *)
      echo "error: unknown flag '$arg'" >&2
      exit 1
      ;;
  esac
done

TARGETS=()

# Repo-local generated outputs and Python bytecode caches.
if [[ -d "$ROOT_DIR/dist" ]]; then
  TARGETS+=("$ROOT_DIR/dist")
fi
while IFS= read -r -d '' p; do
  TARGETS+=("$p")
done < <(find "$ROOT_DIR" -path "$ROOT_DIR/.git" -prune -o -path "$ROOT_DIR/upstream" -prune -o -name "__pycache__" -print0 -prune -o \( -name "*.pyc" -o -name "*.tmp" \) -print0)

# Repo-scoped leftover temp files/dirs in /tmp (never touches unrelated /tmp entries).
for pat in /tmp/bnix-* /tmp/bloody_nix_* /tmp/bloody-nix-* /tmp/blood-*.tar.gz; do
  if [[ -e "$pat" ]]; then
    TARGETS+=("$pat")
  fi
done

# Optional pruning of inactive Blood toolchains (always preserves active symlink target).
if [[ "$PRUNE_TOOLCHAINS" -eq 1 && -d "$HOME/.blood/toolchains" && -L "$HOME/.blood/bin/blood" ]]; then
  active_target="$(readlink -f "$HOME/.blood/bin/blood")"
  active_dir="$(dirname "$active_target")"
  for dir in "$HOME/.blood/toolchains"/*; do
    [[ -d "$dir" ]] || continue
    resolved="$(readlink -f "$dir")"
    if [[ "$resolved" != "$active_dir" ]]; then
      TARGETS+=("$dir")
    fi
  done
fi

if [[ "${#TARGETS[@]}" -eq 0 ]]; then
  echo "ok: nothing to clean"
  exit 0
fi

for t in "${TARGETS[@]}"; do
  size="$(du -sh "$t" 2>/dev/null | awk '{print $1}' || echo '?')"
  if [[ "$APPLY" -eq 1 ]]; then
    rm -rf "$t"
    echo "removed ($size): $t"
  else
    echo "would remove ($size): $t"
  fi
done

if [[ "$APPLY" -eq 0 ]]; then
  echo "dry-run only; re-run with --apply (add --old-toolchains to prune inactive ~/.blood/toolchains/*)"
else
  echo "ok: cleanup complete"
fi
