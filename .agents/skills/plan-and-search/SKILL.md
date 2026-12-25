---
name: plan-and-search
description: >-
  Searches upstream/nix C++ sources, existing crates/* modules, and Blood's
  std.sig before planning any port, refactor, or new feature in bloody-nix.
---

# Plan & Search (`bloody-nix`)

1. **Locate the upstream trio first**
   - `upstream/nix/src/<lib>/<name>.cc`
   - `upstream/nix/src/<lib>/include/nix/<short>/<name>.hh` (and `*-inline.hh`)
   - `upstream/nix/src/<lib>-tests/<name>.cc` (when present)
   - Record exact line counts with `wc -l`.

2. **Reuse existing Blood code & stdlib**
   - Scan `crates/*/`, `spec/`, and `~/.blood/toolchains/*/share/skill/std.sig` before inventing helpers.
   - Check crate boundary: keep `nix_util`, `nix_store`, and `nix_expr` **100% zero C FFI**; isolate `std.os.DirFd` / `std.os.Libc` inside `crates/nix-util-os/`.

3. **Run baseline coverage check**
   ```sh
   ./scripts/coverage_audit.sh
   ```

4. **Commit to a small, verifiable plan**
   - List exact files to create/edit, public declarations to port vs defer, error enum variants, and which tests (`*_tests.blood`, `tests/eval/`, `tests/parse/`, `tests/integration/run.sh`, `scripts/diff_fuzz.py`) prove parity with `nix 2.35.6`.
