---
name: upgrade-blood
description: >-
  Checks for newer anomalyco/blood releases and upgrades the toolchain
  autonomously with SHA-256 verification, rewrite passes, CI sync, and full
  sanitizer verification.
---

# Upgrade Blood Toolchain

1. **Check installed vs latest**
   ```sh
   ./scripts/upgrade_blood.sh --check
   ```
   Stop if already up-to-date.

2. **Install & verify SHA-256**
   ```sh
   ./scripts/upgrade_blood.sh --apply
   ```
   Keep the previous directory under `~/.blood/toolchains/` until verification passes so rollback is instant.

3. **Apply rewrite passes if recommended**
   ```sh
   blood rewrite --pass <pass-name> --allow-dirty
   ```
   Re-check `git diff` carefully before continuing.

4. **Sync repo metadata & verify**
   - Update `BLOOD_VERSION`, `BLOOD_ARCHIVE`, and `BLOOD_SHA256` in `.github/workflows/ci.yml`.
   - Update version references in `AGENTS.md`, `README.md`, and `.agents/skills/port-nix-module/SKILL.md`.
   - Run `./scripts/check.sh --sanitizers && ./scripts/test_suite.sh --fuzz && ./scripts/bench.sh`.
   - If any lane fails, revert the symlink in `~/.blood/bin/` and report the exact compiler/test regression.
