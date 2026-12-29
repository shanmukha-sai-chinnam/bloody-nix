# Blood Upgrade Kit (Plugin)

Reusable Antigravity plugin packaging the PR-only Blood upgrade loop, workspace code audit skill, four specialist subagents (three read-only), standing safety rule, and lifecycle hooks.

## Contents

- `plugin.json` — plugin manifest (`blood-upgrade-kit`)
- `skills/blood-upgrade/` — worktree PR upgrade skill + `scripts/blood_upgrade_workflow.py`
- `skills/blood-code-audit/` — workspace audit skill
- `agents/` — `release-notes-reader`, `package-migrator`, `upgrade-verifier` (read-only), `upgrade-reviewer` (read-only)
- `rules/AGENTS.md` — always-on PR-only, crypto-freeze, test-integrity, and sandbox rules

## Validation

```sh
agy plugin validate plugins/blood-upgrade-kit
```
