---
trigger: always_on
---

# Zero-Drift & Zero-Duplication Push Policy

Before committing or pushing any change to `bloody-nix`:

1. **Doc & spec sync (enforced automatically by `PreToolUse` hook + CI):**
   - Run `python3 -B ./scripts/sync_stats.py --write` whenever modules, tests, builtins, fixtures, fuzz tests, or `workspace.blood` crates change.
   - Confirm `python3 -B ./scripts/sync_stats.py --check` passes across `README.md`, `SECURITY.md`, `AGENTS.md`, `spec/syntax.md`, `docs/index.html`, `docs/roadmap.md`, and `tests/README.md`.
   - When changing CLI subcommands, evaluator capabilities, or module layout, update `spec/syntax.md`, `spec/store-paths.md`, and `docs/architecture.md` in the same commit.

2. **No duplicated helpers:**
   - Reuse shared helpers instead of copying them across modules (e.g., `nix_store_os.sqlite_helpers` for `bsqlite` cell decoding, `nix_expr.parser.dedent_indented` for `''...''` dedent, `nix_util.strings` / `nix_util.canon_path` / `nix_util.hash`).
   - Run `./scripts/coverage_audit.sh` (hard-fails on missing `*_tests.blood`, `TODO`/`FIXME`/`HACK`, non-test `assert`, reserved `*_spec`/`*_test`, and duplicate `rs.cell` matching).

3. **Keep `git status` clean and verify every push:**
   - Run `./scripts/check.sh` (and `--sanitizers` for memory/wire/evaluator changes) before pushing.
   - Confirm `ci.yml` (and `pages.yml` when `docs/**` changed) succeed on GitHub Actions.
