# bloody-nix

Incremental port of [Nix](https://github.com/NixOS/nix) (C++) to [Blood](https://github.com/anomalyco/blood).

- **Workspace (`workspace.blood`):** `crates/nix-util`, `crates/nix-util-os`, `crates/nix-store`, `crates/nix-store-os`, `crates/nix-expr`, `crates/nix-builder`, `crates/nix-fetchers`, `crates/bloody-nix-hash`, `crates/bloody-nix-eval`, `crates/bloody-nix-store`, `crates/bloody-switch`, `crates/bloody-init`, `crates/bloody-coreutils`
- **Reference C++ checkout (git-ignored):** `upstream/nix` at commit `1e58ec10a440517a3ff81decac8d501f369ac3d6`
- **Toolchain:** Blood (single pin in `.github/workflows/ci.yml` + `nix_util.version`), Nix parity ref (`nix_util.version.NIX_PARITY_VERSION`), Clang `23.1.7`, glibc `2.44`, binutils `2.46` (`ld.bfd`)
- **Goal:** Linux x86_64 only (`no macOS/BSD/Windows`), full Nix (C++) core port powering pure-Blood BloodyOS with **`0` runtime `*.nix`** (`config.blood` + `bloody.lock`) and **no `nixpkgs` migration**.

## Standing Rules

- **NixOS-WSL only.** Never run dev/build/test commands on the Windows host.
- **Never run bare `blood test` or `--engine native --dev`** (TLS link mismatch under `ld.bfd` 2.46 + `clang` 23.1.7). Enforced by `.agents/hooks/safety_gate.py`.
- **PR-only workflow.** Never push directly to `main`, push tags, or publish releases (`gh release create/upload/edit/delete`). Run Blood upgrades in a worktree on `upgrade/blood-<version>`. Isolated `subagent-*` worktrees may commit without doc sync (`coverage_audit.sh` still runs; parent syncs docs before pushing). Ask before merging PRs or publishing releases.
- **Crypto/TLS freeze.** `crates/nix-util/crypto.blood` and `crates/nix-util/hash.blood` already use `std.crypto.*` (marked unaudited by Blood's `UPGRADE.md`). Do not add or swap `std.crypto`, `pkg/crypto`, `pkg/tls`, `pkg/jwt`, `pkg/bls`, `pkg/kzg`, `pkg/merkle`, or `pkg/secp256k1` without explicit user approval.
- **Test integrity & parity.** Never weaken, skip, or delete tests. Preserve upstream Nix `2.35.6` parity. On Blood bugs, produce a minimal repro, draft an upstream issue, and hold the pin on the last good version.
- **Sandbox.** Keep the terminal sandbox enabled (`Auto` or `Request Review`); never use `Turbo`.
- **GitHub tooling.** Use `github` MCP for PRs and issues; use `gh` CLI only for releases and Actions runs.

## Verification

```sh
./scripts/check.sh                # full gate (writes verification stamp on exit 0)
./scripts/check.sh --fast         # rapid loop: check, lint, VM release tests
./scripts/check.sh --sanitizers   # adds --guard, --ubsan, --asan, VM fuzz lane
./scripts/bootstrap_check.sh      # self-hosting check: rebuild all 6 binaries identically (--lto thin)
./scripts/test_qemu.sh            # QEMU Linux serial boot smoke test
python3 -B ./scripts/sync_stats.py --write   # sync doc/spec/tree counts
```

## `.agents/` Layout

- **Rules:** `upgrade-safety.md`, `zero-drift-and-dedup.md`
- **Skills:** `blood-upgrade`, `blood-code-audit`, `bloodyos-dev`, `debug-blood`, `plan-and-search`, `port-nix-module`
- **Subagents:** `release-notes-reader` (read-only), `package-migrator`, `upgrade-verifier` (read-only), `upgrade-reviewer` (read-only)
- **Hooks:** `safety_gate.py` (`PreToolUse`), `session_context.py` (`SessionStart`), `pre_invocation_drift.py` (`PreInvocation`), `stop_gate.py` (`Stop`)

## Blood Gotchas (Pinned Toolchain)

- Inherent methods: `pub fn Type.method(p: Type, ...)` (no `impl Type`, no `self`).
- Mutability precedes parameter name: `mut x: T`; write `mut x` at call sites.
- No `if let`: use `if expr is .Some(v) { ... }` or `let .Some(v) = expr else { ... }`.
- Pattern trap: `{ CONST }` always binds a local; write `{ CONST: CONST }` to match a constant or unit variant.
- `catch` arms must name the error type (`MyError.Variant`); no empty/silent catches.
- Never name library modules `*_spec.blood` / `*_test.blood` (`blood build` excludes them).
- VM fuzz tests (`-k "fuzz:"`) must use `layer std.sys.Fs.Empty` (not `SystemFs`).
