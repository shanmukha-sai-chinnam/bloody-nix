## Summary

<!-- What changed and why? Reference upstream Nix `.hh`/`.cc` files or BloodyOS target if applicable. -->

## Verification

- [ ] `./scripts/check.sh` passed
- [ ] `./scripts/check.sh --sanitizers` (for memory/wire/evaluator changes)
- [ ] `./tests/os/run.sh` (for `bloody-switch`, `bloody-init`, `os/`, or `build_rootfs.sh` changes)
- [ ] `python3 -B ./scripts/sync_stats.py --check` & `./scripts/coverage_audit.sh` passed

## Notes

<!-- Any intentional differences from NixOS/nix or follow-ups. -->
