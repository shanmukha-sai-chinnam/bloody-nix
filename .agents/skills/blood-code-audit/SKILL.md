---
name: blood-code-audit
description: Runs a workspace-wide correctness, safety, sanitizer, crypto-freeze, and upstream Nix parity audit across all 13 bloody-nix crates.
---

# Workspace Code Audit

## Scope
All 13 workspace crates in `workspace.blood`: `nix-util`, `nix-util-os`, `nix-store`, `nix-store-os`, `nix-expr`, `nix-builder`, `nix-fetchers`, `bloody-nix-hash`, `bloody-nix-eval`, `bloody-nix-store`, `bloody-switch`, `bloody-init`, and `bloody-coreutils`.

## Checklist

1. **Automated gates (never run bare `blood test` or `--engine native --dev`)**
   ```sh
   ./scripts/check.sh --sanitizers
   ```
   Verify `blood check`, `blood lint`, VM release tests, native release tests, `--guard`, `--ubsan`, `--asan`, VM fuzz lane, CLI smoke tests, `test_suite.sh`, `sync_stats.py --check`, `test_hooks.py`, and `coverage_audit.sh`.

2. **OS & determinism checks (when OS/control-plane/toolchain changed)**
   ```sh
   ./tests/os/run.sh
   ./scripts/bootstrap_check.sh
   ```
   Confirm Stage 1 and Stage 2 rebuild all 6 binaries with identical SHA-256 checksums (`--lto thin`).

3. **Safety & boundary review**
   - Guard unsigned underflow, `u8` shift-by-8 traps, and `start + len` overflow (`len > total - start`).
   - Return typed errors instead of panics/asserts in library code.
   - Ensure no `empty_catch_swallow` or `silent_catch`.
   - Flag any SQL wildcard injection, path traversal, or symlink escape risks.
   - Check `git diff` to confirm no tests were weakened, skipped, or deleted.

4. **Unaudited crypto & TLS inventory**
   - Document current `std.crypto.*` usage in `crates/nix-util/crypto.blood` and `crates/nix-util/hash.blood` (Blood's `UPGRADE.md` marks `std.crypto` unaudited).
   - Flag any new imports of `std.crypto`, `pkg/crypto`, `pkg/tls`, `pkg/jwt`, `pkg/bls`, `pkg/kzg`, `pkg/merkle`, or `pkg/secp256k1` as requiring explicit user approval.

5. **Differential parity**
   - Run `python3 -B ./scripts/diff_fuzz.py` when evaluator/parser/printer code changed.
   - Use `python3 -B ./scripts/debug_diff.py` to minimize any mismatch against `nix 2.35.6`.

6. **Report format**
   - Cite exact command outputs, exit codes, and `file:line` references for every finding.
   - Group findings by severity (`critical`, `high`, `medium`, `low`) and distinguish verified facts from open questions.
