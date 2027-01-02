---
name: blood-upgrade
description: Upgrades bloody-nix to a newer anomalyco/blood release in an isolated Git worktree on upgrade/blood-<version>, runs package-level migrations, verifies check/bootstrap/QEMU gates, and opens a PR with a walkthrough artifact.
---

# Blood Upgrade Loop

## Preconditions
- Never upgrade directly on `main`, never push to `main`, never publish a release, and never switch crypto/hashing/signature/TLS code to Blood's unaudited packages without explicit user approval.
- Keep the terminal sandbox enabled (never use the `Turbo` preset).
- Hybrid GitHub tooling: use the `github` MCP server for PRs and issues; use `gh` CLI only for release metadata and Actions run checks.

## Steps

1. **Check target version**
   - Read `BLOOD_VERSION` and `BLOOD_SHA256` from `.github/workflows/ci.yml` and compare against `anomalyco/blood` latest release (`gh release view --repo anomalyco/blood --json tagName,assets` or `scripts/upgrade_blood.sh --check`).
   - If already current, stop and report.

2. **Create isolated worktree**
   ```sh
   git worktree add ../bnix-upgrade-<ver> -b upgrade/blood-<ver> main
   ```
   All subsequent edits and commands run inside `../bnix-upgrade-<ver>`.

3. **Read release notes & migration guide**
   - Delegate to the read-only `release-notes-reader` subagent to read every release note between the pinned tag and `<ver>`, plus `share/migrations/UPGRADE.md` and `share/migrations/api-diff.txt` from the new toolchain.
   - Review breaking changes, CLI/store format bumps, and unaudited-library warnings before editing code.

4. **Update toolchain & lockfiles**
   - Install `<ver>` into `~/.blood/toolchains/<ver>` with SHA-256 verification (keeping the previous toolchain directory for rollback).
   - Update `BLOOD_VERSION`, `BLOOD_ARCHIVE`, and `BLOOD_SHA256` in `.github/workflows/ci.yml`, plus `BLOOD_VERSION` in `crates/nix-util/version.blood` (enforced together by `sync_stats.py` — do not scatter patch numbers across docs or skills).
   - Run `blood pkg update` to update `package.lock` (verify `bsqlite` tag/hash matches `<ver>`).
   - Run applicable `blood rewrite --to <ver> --from <old>` (inspect diff, then `--apply`).

5. **Migrate affected crates**
   - For changes spanning multiple crates, run `/run-workflow` using `.agents/skills/blood-upgrade/scripts/blood_upgrade_workflow.py` (one `package-migrator` per affected crate).
   - Escalate to `/boost` only for failures that resist normal debugging.
   - Never weaken, skip, or delete tests. If blocked by a Blood compiler/stdlib bug, create a minimal repro, draft an upstream issue, revert the pin to the last good version, and stop to report.

6. **Verify end-to-end**
   - Delegate to the read-only `upgrade-verifier` subagent to run:
     - `./scripts/check.sh --sanitizers` (writes the verification stamp on exit `0`)
     - `./scripts/bootstrap_check.sh`
     - `./scripts/test_qemu.sh` (after `./scripts/build_rootfs.sh --target qemu-x86_64 --out dist/os` when kernel/QEMU are available)
   - Delegate to the read-only `upgrade-reviewer` subagent to audit `git diff main...HEAD` for weakened tests, crypto/TLS swaps, Nix parity regressions, and doc drift.

7. **Selective feature adoption**
   - Adopt new Blood `std`/`pkg`/CLI features only when they replace hand-written code or measurably improve performance (excluding crypto/hashing/TLS without approval).

8. **Docs site check**
   - Skip the browser check while GitHub Pages remains disabled (`404`). If a docs site is re-enabled later, inspect it with the `browser` subagent.

9. **Open PR & walkthrough**
   - Run `python3 -B ./scripts/sync_stats.py --write` if counts changed; confirm `sync_stats.py --check`, `actionlint .github/workflows/*.yml`, and `./scripts/coverage_audit.sh` pass.
   - Push `upgrade/blood-<ver>` (never `main` or tags) and open a PR via `github` MCP attaching a walkthrough artifact covering: changes, features adopted vs. skipped, test results, and benchmark deltas.
   - Stop and wait for user review before merging.

10. **Post-merge**
    - After user approval and merge, use `/learn` to capture recurring gotchas and update this skill if the workflow changed.
