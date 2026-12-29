# bloody-nix

Incremental port of [Nix](https://github.com/NixOS/nix) (C++) to [Blood](https://github.com/anomalyco/blood).

- **Repository:** `https://github.com/shanmukha-sai-chinnam/bloody-nix` (`main`)
- **Workspace:** `workspace.blood` (`crates/nix-util`, `crates/nix-util-os`, `crates/nix-store`, `crates/nix-store-os`, `crates/nix-expr`, `crates/nix-builder`, `crates/nix-fetchers`, `crates/bloody-nix-hash`, `crates/bloody-nix-eval`, `crates/bloody-nix-store`, `crates/bloody-switch`, `crates/bloody-init`, `crates/bloody-coreutils`)
- **Reference C++ checkout (git-ignored):** `upstream/nix` at commit `1e58ec10a440517a3ff81decac8d501f369ac3d6` (sparse: `src/libutil`, `src/libutil-tests`, `src/libstore`, `src/libexpr`)
- **Toolchain:** Blood `0.0.26` (`~/.blood/bin/blood`), Nix `2.35.6`, Clang `21.1.8`, glibc `2.44`, binutils `2.46` (`ld.bfd`)
- **Porting environment:** [Antigravity 2.x](https://antigravity.google/) with Helium

## Verification

Always run:

```sh
./scripts/check.sh          # full gate (check, lint, VM/native, CLIs, test_suite, scripts/docs/stats, audit)
./scripts/check.sh --fast   # rapid dev loop (~2s warm): check, lint, VM release tests
./scripts/check.sh --sanitizers  # also run --guard, --ubsan, --asan
```

Keep doc counts synced automatically with `python3 ./scripts/sync_stats.py --write` (enforced by `--check` in CI).

> On NixOS-WSL (`ld.bfd` binutils `2.46` + `clang 21`), bare `blood test` (`--engine native --dev`) fails linking with a `__blood_heap_allocs` TLS mismatch. Use `./scripts/check.sh` or `--release`. A `.agents/hooks.json` `PreToolUse` hook enforces this.

## Antigravity Workflow (`.agents/`)

- Rules:
  - `.agents/rules/autonomous-toolchain.md` — proactive Blood upgrades, verification, and test-gap closure without prompting for routine maintenance
- Skills:
  - `.agents/skills/e2e-port-workflow/SKILL.md` — end-to-end orchestration (upgrade check → plan → port → debug → audit → release)
  - `.agents/skills/plan-and-search/SKILL.md` — upstream trio, `crates/*`, and `std.sig` discovery before coding
  - `.agents/skills/port-nix-module/SKILL.md` — porting a `src/libutil` module to `crates/nix-util`
  - `.agents/skills/debug-blood/SKILL.md` — compiler, borrow, TLS linker, VM/native, and differential parity debugging
  - `.agents/skills/upgrade-blood/SKILL.md` — SHA-256-verified Blood toolchain upgrade & rewrite workflow
  - `.agents/skills/bloodyos-dev/SKILL.md` — vanilla BloodyOS control-plane dev, speed, determinism, and 6/6 bootstrap workflow
  - `.agents/skills/bloody-nix-audit/SKILL.md` — x10 correctness, sanitizer, and CLI parity audit
  - `.agents/skills/release-and-pages/SKILL.md` — doc sync, SVG/JS checks, push, and CI/Pages verification
- Hooks (`.agents/hooks.json`):
  - `safety_gate.py` (`PreToolUse`) — blocks broken `--engine native --dev` test runs, enforces `sync_stats.py --check` + `coverage_audit.sh` on `git commit`/`git push`, and asks before destructive git/`upstream` commands
  - `session_context.py` (`SessionStart`) — injects live `HEAD`, `sync_stats.py --check` truth/drift flag, top 3 unchecked `[ ]` roadmap items, Blood version, and cached 24h update check
  - `pre_invocation_drift.py` (`PreInvocation`) — silent when clean; injects `DRIFT_DETECTED` on `invocationNum == 0` if docs/tree/CLIs drifted
  - `stop_gate.py` (`Stop`) — blocks finishing a dirty turn when `sync_stats.py --check` or `coverage_audit.sh` fails (guarded by `continuationActive`)

## Scripts (`scripts/`)

- `./scripts/check.sh [--fast] [--sanitizers] [--skip-cli] [--filter PAT]` — timed gate (`--fast` ~2s warm; full runs check, lint, VM/native/sanitizers, CLI smoke, `test_suite.sh`, `bash -n`, `py_compile`, `sync_stats.py --check`, docs, audit)
- `./scripts/sync_stats.py [--check | --write]` — validates or updates module/test/builtin/fixture/tree/CLI parity across `README.md`, `SECURITY.md`, `AGENTS.md`, `spec/syntax.md`, `docs/architecture.md`, `docs/roadmap.md`, and `tests/README.md`
- `./scripts/test_suite.sh [--fuzz]` — golden, negative-span, store, `lib/*.nix`, `tests/lang/`, `tests/integration/run.sh`, `scripts/diff_fuzz.py`, VM fuzz lane
- `./scripts/debug_diff.py` / `./scripts/diff_fuzz.py` — minimize and fuzz expression parity against `nix 2.35.6`
- `./scripts/coverage_audit.sh` — crate/module/test/fixture counts, upstream `.cc` inventory, untested modules, smell & duplicate-helper scan
- `./scripts/upgrade_blood.sh [--check | --apply]` — checks/installs latest `anomalyco/blood` release with SHA-256 verification
- `./scripts/release_artifacts.sh [OUT_DIR]` — builds release CLIs into `dist/release/`, writes/verifies `SHA256SUMS`, and emits CycloneDX 1.5 `sbom.cdx.json`
- `./scripts/build_rootfs.sh [--target wsl-x86_64|qemu-x86_64]` — builds deterministic BloodyOS rootfs tarball/initramfs + `SHA256SUMS` into `dist/os/`
- `./scripts/cleanup.sh [--dry-run | --apply] [--old-toolchains]` — previews or removes local `dist/`, `__pycache__/`, `*.pyc`/`*.tmp`, repo-scoped `/tmp/bnix-*` dirs, and optionally inactive `~/.blood/toolchains/*`
- `./scripts/bench.sh` — release build times, CLI throughput, and peak RSS

## Porting & Parity Checklist

1. **Read the full upstream trio first:** `.hh`, `.cc`, and `src/libutil-tests/*.cc` (plus `*-inline.hh` / `*-shared.cc`).
2. **Account for every public declaration:** port every function, overload, default helper, enum variant, and error condition — or record omitted/deferred/C++-only items in the module header and `docs/architecture.md`.
3. **Reuse existing `nix_util` modules and Blood stdlib** (`std.sig` in `~/.blood/toolchains/v0.0.26/share/skill/std.sig`) instead of duplicating helpers.
4. **Safety & complexity:**
   - Guard unsigned underflow, `u8` shift-by-8 traps, and `start + len` overflow (`len > total - start`).
   - Return typed errors instead of `assert`/panic; preserve C++ error-check precedence.
   - Use `std.bytes.Bytes.with_capacity` + `push_bytes` instead of byte-by-byte or `O(N²)` copy loops.
   - No `empty_catch_swallow` or `silent_catch`; propagate with `?` or return an explicit fallback/error.
5. **Tests & parity:** port upstream tests plus empty, boundary, invalid-input, trailing-byte, and `nix 2.35.6` / `git` / RFC cross-checks.
6. **Docs:** update `README.md`, `docs/roadmap.md` (with C++ line counts), and `docs/architecture.md` stats when counts change.

## Blood 0.0.26 Gotchas

- Inherent methods: `pub fn Type.method(p: Type, ...)` (no `impl Type`, no `self` parameter name).
- Mutability goes before the parameter name: `mut x: T` (not `x: mut T`); write `mut x` at call sites.
- No `if let`: use `if expr is .Some(v) { ... }` or `let .Some(v) = expr else { ... }`.
- `catch` arms must name the error type (`MyError.Variant`), not bare/leading-dot variants.
- `std.os.args()` excludes `argv[0]`.
- Top-level constants use `pub const`, not `pub let`.
- `std.bytes.Bytes.view_of()` replaces `.as_slice()`; `std.text.from_utf8_slice` reads `[u8]`.
- `blood build` excludes `*_spec.blood` / `*_test.blood` (only `blood check`/`test` load them); never name library modules `*_spec.blood`.
- `std.sig` quick-ref: `std.bytes.of_str(s)` returns `Vec<u8>`; `std.sys.Fs.read(p)` returns `Vec<u8>`; `std.time.Duration { ns: ms * 1_000_000i64 }`; temp dirs use `std.r#test.TempDir.with_prefix("pfx-")` (needs `SystemFs` + `SystemEnv`); pure VM fuzz/no-FS tests use `layer std.sys.Fs.Empty`; `std.sys.Stat` lacks `.uid` (use `std.sys.FsSys.lstat` + `std.sys.stat_uid(st)`); `std.os.current_euid()` needs no effect; literal `$` in strings is `$$`.
- Note: `blood test --engine vm -k "fuzz:"` refuses any test that provides `std.sys.SystemFs` — use `std.sys.Fs.Empty` for pure VM fuzz tests.
- Reusable helpers: `nix_util.file_system.dir_of`, `nix_util.strings.contains_byte`, `nix_util.hash.{hash_bytes, parse_hash_algo}`, `nix_util.util.{string_to_i64, string_to_u64}`, `nix_expr.parser.{dedent_indented, dedent_indented_bytes}`, `nix_store_os.sqlite_helpers`.
