---
name: debug-blood
description: >-
  Systematic debugging runbook for Blood compiler/borrow/effect errors,
  NixOS-WSL linker mismatches, VM vs native test divergences, and sanitizer
  or differential fuzz failures in bloody-nix.
---

# Debug Blood & Parity Failures

1. **Reproduce with the smallest command**
   - Compiler / type / borrow: `blood check`
   - Single test (native release): `blood test '<name>' --engine native --release`
   - Single test (VM + trace): `blood test --trace '<name>' --engine vm`
   - Memory / UB: `blood test '<name>' --engine native --release --guard` (or `--ubsan` / `--asan`)
   - Eval mismatch: `bloody-nix-eval --expr '<e>'` vs `nix eval --expr '<e>'` (or `python3 ./scripts/diff_fuzz.py --eval-bin <bin> --seed <S>`)

2. **Check known Blood `0.0.23` gotchas first**
   - Bare `blood test` (`--engine native --dev`) hits an `ld.bfd` TLS link mismatch on NixOS-WSL; always use `--release` or `--engine vm`.
   - `use_after_move`: `.clone()` values reused after struct construction or moves.
   - `FormatError`: match `nix_util.FormatError { kind, .. } => kind == nix_util.FormatErrorKind.OddLength`.
   - `mut` precedes parameter name (`mut x: T`), and callers pass `mut x`.
   - `catch` arms must name the error type; no `if let` (use `if expr is .Some(v)`).
   - `str` has no `+` operator (use `"${a}${b}"`; escape literal `$` as `$$`).
   - `blood test --fuzz` requires seeded tests on `--engine vm`; `--release` cannot combine with `--engine vm`.

3. **Fix root cause & lock in regression**
   - Add a minimal unit test, golden/negative-span fixture in `tests/`, or `diff_fuzz.py` case, then run `./scripts/check.sh`.
