# bloody-nix

Incremental port of Nix (C++, https://github.com/NixOS/nix) to Blood.

- Workspace root: `workspace.blood`
- Reference C++ checkout (git-ignored): `upstream/nix` (commit `1e58ec10a440517a3ff81decac8d501f369ac3d6`, sparse: `src/libutil`, `src/libutil-tests`)
- Verify changes with:
  `blood check && blood lint && blood test --engine vm && blood test --engine native --release`
  (Default `--engine native --dev` fails linking on NixOS-WSL `ld.bfd` binutils 2.46 + `clang 21` TLS mismatch.)
- Do not create a GitHub remote, commit, or push until explicitly asked.

## Porting & Parity Checklist (every module / phase)

1. **Read full upstream trio before coding:** `.hh`, `.cc`, and matching `src/libutil-tests/*.cc` (plus any `*-shared.cc` / `*-inline.hh`).
2. **Account for every public declaration:** port every function, overload, default helper, enum variant, and error condition — or explicitly record each omitted/deferred/C++-only item in the module header comment and `docs/architecture.md`.
3. **Check Blood safety & complexity pitfalls before finishing:**
   - Guard unsigned underflow, `u8`/shift-by-width traps, and `start + len` overflow (`len > total - start`).
   - Prefer typed errors over `assert`/panic; preserve C++ error-check precedence when specified.
   - Avoid `O(N²)` buffer shrink/copy loops in hot paths.
   - No silent `empty_catch_swallow`; propagate with `?` or return an explicit fallback/error.
4. **Port upstream tests & key edge cases** (empty, boundary, invalid-input error positions/kinds, overflow, and `nix` CLI cross-checks for hash/encoding formats).
5. **Update docs at phase end:** `README.md`, `docs/roadmap.md` (file + C++ line counts), and `docs/architecture.md` (intentional/deferred differences).
