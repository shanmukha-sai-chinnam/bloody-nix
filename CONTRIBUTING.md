# Contributing

Thanks for checking out `bloody-nix`! Keep changes small, tested, and aligned with upstream `NixOS/nix` (`1e58ec10a440517a3ff81decac8d501f369ac3d6`).

## Setup & Checks

```sh
nix develop                       # or: nix-shell
./scripts/check.sh                # check, lint, VM + native tests, CLIs, diff suite, docs, audit
./scripts/check.sh --sanitizers   # adds --guard, --ubsan, --asan, and VM fuzz lane
./tests/os/run.sh                 # BloodyOS rootfs determinism, parity, chaos & chroot suite
./scripts/test_qemu.sh            # QEMU Linux bzImage boot smoke test (needs qemu + bzImage)
```

> On NixOS-WSL (`ld.bfd` binutils `2.46` + `clang 23.1.7`), bare `blood test` (`--engine native --dev`) hits a TLS link mismatch. Always use `./scripts/check.sh` or `--release`.

## Rules

- **Zero C FFI in pure crates:** `nix_util`, `nix_store`, `nix_expr`, and `nix_fetchers` stay pure Blood. No raw C `extern` symbols anywhere.
- **Reuse existing helpers:** check `nix_util.*`, `nix_store_os.sqlite_helpers`, and Blood's `std.sig` before writing new helpers.
- **Tests & parity:** every bug fix or ported feature needs matching unit tests and, for evaluator/CLI changes, differential parity checks against `nix 2.35.6` (`scripts/diff_fuzz.py`).
- **Keep docs synced:** run `python3 -B ./scripts/sync_stats.py --write` when counts/builtins/crates change. Pure docs commits should include `[skip ci]` (CI also ignores `*.md` and `docs/**`).
- **Never name library modules `*_spec.blood` or `*_test.blood`** (excluded by `blood build`).

## Pull Requests

- Use conventional commit prefixes (`feat:`, `fix:`, `refactor:`, `docs:`, `chore:`, `ci:`).
- Describe what upstream `.hh`/`.cc` (or BloodyOS feature) changed and paste observed `./scripts/check.sh` output.
- Security issues go through [SECURITY.md](SECURITY.md), not public exploits.
