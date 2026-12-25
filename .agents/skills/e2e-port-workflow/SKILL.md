---
name: e2e-port-workflow
description: >-
  End-to-end workflow orchestrating Blood version check, upstream planning,
  module porting, auditing, integration/differential fuzzing, doc sync, and
  CI/Pages verification for bloody-nix.
---

# End-to-End Port Workflow

Execute each stage in order (do not prompt for routine reversible steps):

1. **Toolchain check (`upgrade-blood`)** — Run `./scripts/upgrade_blood.sh --check`; upgrade proactively if a newer stable release is available.
2. **Plan & search (`plan-and-search`)** — Read upstream `.hh`/`.cc`/tests, reuse existing `crates/*` and `std.sig`, run `./scripts/coverage_audit.sh`.
3. **Port (`port-nix-module`)** — Implement module(s) with typed errors, overflow/bounds guards, and full unit tests.
4. **Debug (`debug-blood`)** — Resolve compiler/borrow/test/parity issues by root cause with regression tests.
5. **Audit & test (`bloody-nix-audit`)** — Run `./scripts/check.sh --sanitizers` (covers `check`, `lint`, VM + native + `--guard`/`--ubsan`/`--asan`, `tests/integration/run.sh`, `scripts/diff_fuzz.py`, golden/negative-span tests, and docs/SVG/JS validation).
6. **Release & verify (`release-and-pages`)** — Sync counts in `README.md`, `docs/roadmap.md`, `docs/index.html`, and `tests/README.md`, commit cleanly, push to `origin/main`, and confirm GitHub Actions `ci` and `pages` succeed.
