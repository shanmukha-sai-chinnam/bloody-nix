---
name: bloody-nix-audit
description: >-
  Runs an end-to-end correctness, safety, sanitizer, and parity audit across
  nix_util and bloody-nix-hash. Use before publishing, after porting a batch, or
  when the user asks to audit or stress-test bloody-nix.
---

# bloody-nix E2E Audit

Run every check below and fix all real bugs discovered (with regression tests).

## Checks

1. **Core check, lint, and dual-engine test suite**
   ```sh
   ./scripts/check.sh
   ```
   Require `ok: check`, `0 lint findings`, and `0` failed/skipped/refused.

2. **Sanitizers (native release)**
   ```sh
   blood test --engine native --release --guard
   blood test --engine native --release --ubsan
   blood test --engine native --release --asan
   ```

3. **Static code smell & duplication scan**
   ```sh
   grep -rnE "TODO|FIXME|HACK|bnix" crates/ README.md docs/ spec/ lib/ tests/ .agents/ scripts/ AGENTS.md || true
   grep -rn "assert " crates/nix-util/*.blood crates/nix-store/*.blood crates/nix-expr/*.blood | grep -v '_tests\.blood$' || true
   grep -rn "len() - " crates/nix-util/*.blood crates/nix-store/*.blood crates/nix-expr/*.blood | grep -v '_tests\.blood$' || true
   ```
   Inspect duplicated helpers across modules and unchecked subtractions.

4. **Upstream parity spot-check**
   - Verify parsers reject trailing garbage bytes (`nar`, `nar_listing`, `git` trees).
   - Verify duplicate entries, invalid filenames, and mismatched hash prefixes fail with typed errors.
   - Verify `std.os.args()` excludes `argv[0]`.

5. **CLI parity & adversarial harness vs `nix 2.35.6`**
   - Build `blood build bloody_nix_hash.main --release -o /tmp/bnh_audit`
   - Test `file` & `path` across `md5`, `sha1`, `sha256`, `sha512`, `blake3` (incl. `0`, `1024`, `1025`, `100000` B chunks).
   - Test `empty`, `empty_dir`, `exec_file`, `sym_to_file`, `dangling_sym`, `space dir`, symlink-to-dir, `/dev/null` rejection.
   - Test adversarial args: extra positional arg, unknown subcommand, dangling flags, `--` separator, `--from sri`, `--from base32`, `--hash-algo` mismatch.
   - Remove `/tmp/bnh_audit` and temp dirs on exit.

6. **Doc consistency**
   - Confirm module count, test count, and C++ line counts match across `README.md`, `docs/roadmap.md`, `docs/architecture.md`, and `docs/index.html`.
