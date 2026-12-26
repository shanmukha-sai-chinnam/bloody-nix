#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "==> bloody-nix crate & test coverage"
for d in crates/nix-util crates/nix-util-os crates/nix-store crates/nix-store-os crates/nix-expr crates/nix-builder crates/nix-fetchers; do
  mods="$(find "$d" -maxdepth 1 -type f -name '*.blood' ! -name '*_tests.blood' ! -name 'lib.blood' ! -name 'package.blood' | wc -l | tr -d ' ')"
  tests="$(grep -rn '^test "' "$d"/*_tests.blood 2>/dev/null | wc -l | tr -d ' ')"
  printf "  %-20s %3s modules   %3s tests\n" "$d" "$mods" "$tests"
done

echo "==> fixture counts (tests/)"
eval_pos="$(find tests/eval -name '*.nix' ! -name 'err_*.nix' | wc -l | tr -d ' ')"
eval_err="$(find tests/eval -name 'err_*.nix' | wc -l | tr -d ' ')"
parse_err="$(find tests/parse -name 'err_*.nix' | wc -l | tr -d ' ')"
store_fx="$(find tests/store -type f | wc -l | tr -d ' ')"
printf "  eval positive=%s  eval negative=%s  parse span negative=%s  store fixtures=%s\n" \
  "$eval_pos" "$eval_err" "$parse_err" "$store_fx"

echo "==> upstream C++ inventory (upstream/nix)"
if [[ -d upstream/nix/src ]]; then
  for sub in libutil libstore libexpr; do
    if [[ -d "upstream/nix/src/$sub" ]]; then
      cc_n="$(find "upstream/nix/src/$sub" -maxdepth 1 -name '*.cc' | wc -l | tr -d ' ')"
      printf "  upstream %-10s %3s top-level .cc files\n" "$sub" "$cc_n"
    fi
  done
else
  echo "  (upstream/nix not present)"
fi

echo "==> modules without dedicated *_tests.blood (excluding misc_unit_tests coverage)"
missing=0
for d in crates/nix-util crates/nix-util-os crates/nix-store crates/nix-store-os crates/nix-expr crates/nix-builder crates/nix-fetchers; do
  for f in "$d"/*.blood; do
    case "$f" in *_tests.blood|*/lib.blood|*/package.blood) continue ;; esac
    if [[ ! -f "${f%.blood}_tests.blood" ]]; then
      echo "  $f"
      missing=$((missing + 1))
    fi
  done
done
echo "  total without own *_tests.blood: $missing"
if [[ "$missing" -gt 0 ]]; then
  echo "error: $missing module(s) lack a dedicated *_tests.blood file" >&2
  exit 1
fi

echo "==> static smell & duplication scan"
smells="$(grep -rnE "TODO|FIXME|HACK" crates/ tests/ 2>/dev/null | wc -l | tr -d ' ' || true)"
asserts="$(grep -rnE '^[[:space:]]*assert ' crates/*/*.blood 2>/dev/null | grep -v '_tests\.blood:' | wc -l | tr -d ' ' || true)"
spec_files="$(find crates -type f \( -name '*_spec.blood' -o -name '*_test.blood' \) | wc -l | tr -d ' ')"
dup_cell="$(grep -rn "match rs\.cell(" crates/nix-store-os/*.blood 2>/dev/null | grep -v 'sqlite_helpers\.blood:' | wc -l | tr -d ' ' || true)"
printf "  TODO/FIXME/HACK=%s  non-test assert=%s  reserved *_spec/_test=%s  dup rs.cell=%s\n" \
  "$smells" "$asserts" "$spec_files" "$dup_cell"
if [[ "$spec_files" -gt 0 ]]; then
  echo "error: blood build skips *_spec.blood / *_test.blood; rename them!" >&2
  find crates -type f \( -name '*_spec.blood' -o -name '*_test.blood' \) >&2
  exit 1
fi
if [[ "$smells" -gt 0 || "$asserts" -gt 0 || "$dup_cell" -gt 0 ]]; then
  echo "error: smell/duplication gate failed" >&2
  exit 1
fi

# Detect large duplicated `priv fn` names within the same crate (ignore tests & thin wrappers).
python3 - <<'PY'
import glob, os, re, sys
crates = ["crates/nix-util", "crates/nix-util-os", "crates/nix-store", "crates/nix-store-os", "crates/nix-expr", "crates/nix-builder", "crates/nix-fetchers"]
fn_re = re.compile(r"^priv fn ([a-z_][a-z0-9_]*)\b")
dups = []
for crate in crates:
    seen = {}
    for path in sorted(glob.glob(os.path.join(crate, "*.blood"))):
        # Skip tests and the retained strict reference oracle (`eval_core.blood`).
        if path.endswith("_tests.blood") or os.path.basename(path) == "eval_core.blood":
            continue
        lines = open(path, encoding="utf-8").read().splitlines()
        for i, line in enumerate(lines):
            m = fn_re.match(line)
            if not m:
                continue
            name = m.group(1)
            # `write_value` in print_ambiguous vs value_to_xml serialize different formats (text vs XML).
            if name == "write_value" and crate == "crates/nix-expr":
                continue
            # Measure rough body size until closing brace at col 0.
            end = i + 1
            while end < len(lines) and lines[end] != "}":
                end += 1
            body_len = end - i
            if body_len >= 12:
                seen.setdefault(name, []).append((os.path.basename(path), body_len))
    for name, locs in sorted(seen.items()):
        files = sorted({f for f, _ in locs})
        if len(files) >= 2:
            dups.append(f"  duplicate priv fn '{name}' in {crate}: {', '.join(files)}")
if dups:
    print("error: duplicated large private helpers detected:", file=sys.stderr)
    for d in dups:
        print(d, file=sys.stderr)
    sys.exit(1)
PY
