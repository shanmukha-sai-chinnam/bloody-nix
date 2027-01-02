---
trigger: always_on
---

# Zero-Drift & Zero-Duplication Push Policy

Before committing or pushing any change to `bloody-nix`:

1. **Doc & spec sync (enforced automatically by `PreToolUse` hook + CI):**
   - Run `python3 -B ./scripts/sync_stats.py --write` whenever modules, tests, builtins, fixtures, fuzz tests, or `workspace.blood` crates change.
   - Confirm `python3 -B ./scripts/sync_stats.py --check` passes across `README.md`, `SECURITY.md`, `AGENTS.md`, `spec/syntax.md`, `docs/roadmap.md`, and `tests/README.md`.
   - When changing CLI subcommands, evaluator capabilities, or module layout, update `spec/syntax.md`, `spec/store-paths.md`, and `docs/architecture.md` in the same commit.

2. **Single source of truth (never duplicate facts or helpers):**
   - **Versions:** define workspace/toolchain/parity versions ONLY in `crates/nix-util/version.blood` (all 6 CLIs, `daemon_server`, and `thunk_eval` import it). `BLOOD_VERSION` lives in `.github/workflows/ci.yml` + `nix_util.version.BLOOD_VERSION` and is enforced by `sync_stats.py` — do not scatter patch numbers across prose docs or skills.
   - **Applets & binaries:** `bloody-coreutils --list-applets` (`applets()`) is the single list consumed by `usage()`, `is_applet()`, `scripts/build_rootfs.sh`, and `tests/os/run.sh`. `sync_stats.py` enforces identical 6-binary lists across `scripts/release_artifacts.sh` and standalone `scripts/install.sh`.
   - **Shared helpers:** reuse existing modules instead of copying (e.g., `nix_store_os.sqlite_helpers`, `nix_expr.parser.dedent_indented`, `nix_util.flake_ref`, `nix_util.strings` / `canon_path` / `hash`).
   - Run `./scripts/coverage_audit.sh` (hard-fails on missing `*_tests.blood`, `TODO`/`FIXME`/`HACK`, non-test `assert`, reserved `*_spec`/`*_test`, and duplicate `rs.cell` matching).

3. **Keep `git status` clean and verify every push:**
   - Run `./scripts/check.sh` (and `--sanitizers` for memory/wire/evaluator changes) before pushing.
   - Run `actionlint .github/workflows/*.yml` whenever changing workflow files (and `act -j verify` when Docker is running).
   - Export `PATH` inside test derivation `/bin/sh -c` scripts so tests stay portable between NixOS (`bash`) and Ubuntu (`dash`).
   - Confirm `ci.yml` succeeds on GitHub Actions.
