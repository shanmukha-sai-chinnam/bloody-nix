---
trigger: always_on
---

# Autonomous Toolchain & Maintenance Policy

- Do **not** wait for the user to prompt routine, reversible maintenance decisions on `bloody-nix`:
  - **Blood upgrades:** When `session_context.py` reports a newer `anomalyco/blood` release (or at the start of a porting milestone), run `./scripts/upgrade_blood.sh --check` and proactively apply + run `blood rewrite` + update `.github/workflows/ci.yml` SHA-256 + verify `./scripts/check.sh --sanitizers` (keeping the previous toolchain directory in `~/.blood/toolchains/` for instant rollback if needed).
  - **Verification & audits:** After porting a module or fixing a bug, run `./scripts/check.sh` automatically, and run `--sanitizers` / `./scripts/test_suite.sh --fuzz` / `./scripts/coverage_audit.sh` before finishing a milestone.
  - **Testing gaps:** Whenever a bug is fixed or a new syntax/store feature is ported, add the matching unit test, golden/negative-span fixture in `tests/`, and (for `nix_expr`) verify differential parity via `scripts/diff_fuzz.py`.
- Only pause to ask the user for destructive operations (force-push, history rewrite, deleting user data) or genuinely ambiguous product/design trade-offs.
