---
name: port-nix-module
description: >-
  Ports a C++ module from upstream/nix/src/libutil into crates/nix-util/*.blood with full
  API parity, Blood safety guards, tests, and doc updates. Use when implementing
  or finishing any Nix libutil module or workspace CLI binary in bloody-nix.
---

# Port a Nix Module to Blood

Follow every step in order. Do not skip reading upstream files or updating docs.

## Steps

1. **Read the full upstream trio first**
   - Header: `upstream/nix/src/libutil/include/nix/util/<name>.hh` (plus any `*-inline.hh` or `crypto/*.hh`)
   - Source: `upstream/nix/src/libutil/<name>.cc`
   - Tests: `upstream/nix/src/libutil-tests/<name>.cc` (plus any `*-shared.cc`)
   - Record exact C++ line count with `wc -l`.

2. **Check existing `nix_util` modules before writing helpers**
   - Reuse `nix_util.nar.{read_u64_at, read_pad_at, read_bytes_at, read_str_at, expect_tag_at, validate_symlink_target}`
   - Reuse `nix_util.serialise.{WireWriter, WireReader}`
   - Reuse `nix_util.base16`, `base64`, `base_nix32`, `hash` (all 5 algos incl. BLAKE3, infallible), `filename`, `canon_path`, `strings`, `suggestions`, `ansicolor`, `terminal`, `position`, `source_accessor`
   - Check Blood stdlib signatures in `~/.blood/toolchains/<pinned>/share/skill/std.sig` (pin lives in `.github/workflows/ci.yml`) before inventing utilities.

3. **Account for every public declaration**
   - Port every public function, overload (add named helper if needed), enum variant (exact order), and error condition.
   - Document any omitted, deferred, or C++-only item in both the module header comment and `docs/architecture.md`.

4. **Apply Blood safety & style checks**
   - Guard unsigned underflow, `u8` shift-by-8 traps, and `start + len` overflow (`len > total - start`).
   - Prefer typed error enums over `assert`/panic; preserve C++ error-check precedence.
   - Avoid `O(N²)` copy/shrink loops; use `std.bytes.Bytes.with_capacity` + `push_bytes`.
   - No `empty_catch_swallow` or `silent_catch`; propagate with `?` or return an explicit fallback/error.
   - Name error types in `catch` arms (`MyError.Variant`), put `mut` before param names (`mut x: T`), and write `pub fn Type.method(...)` instead of `impl Type`.

5. **Write `<name>_tests.blood`**
   - Port upstream unit tests plus empty, boundary, invalid-input, overflow, and trailing-byte cases.
   - Cross-check encodings, hashes, NARs, Git objects, and CLI outputs against real `nix 2.35.6` / `git` / RFC vectors.
   - Keep host-effect tests (`std.sys.Env.Test`, `std.sys.Stdio.Capture`, `std.sys.Random.Live`) isolated with `provide { ... }`.

6. **Verify and update docs**
   - Run `./scripts/check.sh` (must exit 0 with `0 lint findings`).
   - If touching CLI code, build and test the binary: `blood build bloody_nix_hash.main --release -o /tmp/bloody-nix-hash`.
   - Update `README.md`, `docs/roadmap.md` (with C++ line counts), and `docs/architecture.md` stats if counts changed.
