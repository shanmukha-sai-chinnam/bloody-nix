---
name: release-and-pages
description: >-
  Validates docs and SVG assets, and pushes bloody-nix changes while
  confirming GitHub Actions CI succeeds cleanly. Use when finishing a
  milestone, updating docs/logo, or pushing to main.
---

# Release, Docs, and CI Verification

## Steps

1. **Sync counts, specs & audit duplication (hard gate)**
   ```sh
   python3 -B ./scripts/sync_stats.py --write   # if modules/tests/builtins/fixtures/fuzz changed
   python3 -B ./scripts/sync_stats.py --check
   ./scripts/coverage_audit.sh
   ```
   - Also keep `spec/syntax.md`, `spec/store-paths.md`, `AGENTS.md`, and `docs/architecture.md` aligned whenever CLI subcommands, evaluator features, or shared helpers change.
   - The `.agents/hooks/safety_gate.py` `PreToolUse` hook automatically runs `sync_stats.py --check` and `coverage_audit.sh` on every `git commit` and `git push` (mirrored in `.githooks/pre-push`).

2. **Validate SVG assets**
   ```sh
   python3 -c 'import xml.etree.ElementTree as ET; ET.parse("docs/assets/bloody-nix-logo.svg"); print("assets ok")'
   ```

3. **Run full verification before committing**
   ```sh
   ./scripts/check.sh
   ```

4. **Commit & push (only when requested or continuing an authorized push loop)**
   - Ensure `upstream/`, `.blood/`, and temp binaries are git-ignored and untracked.
   - Commit with a clear conventional message (`feat:`, `fix:`, `refactor:`, `docs:`, `chore:`).
   - Push to `origin main`.

5. **Verify GitHub Actions CI**
   ```sh
   SHA=$(git rev-parse HEAD)
   gh run list --repo shanmukha-sai-chinnam/bloody-nix --commit "$SHA" --json databaseId,workflowName,status,conclusion
   ```
   Confirm `ci.yml` succeeded on GitHub Actions.
