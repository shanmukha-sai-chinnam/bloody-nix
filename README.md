<p align="center">
  <img src="docs/assets/bloody-nix-logo.svg" alt="bloody-nix logo" width="180" />
</p>

<h1 align="center">🩸 bloody-nix</h1>

<p align="center">
  An incremental port of <a href="https://github.com/NixOS/nix">Nix</a> (C++) to <a href="https://github.com/anomalyco/blood">Blood</a>.
</p>

<p align="center">
  <a href="https://github.com/shanmukha-sai-chinnam/bloody-nix/actions/workflows/ci.yml">
    <img src="https://github.com/shanmukha-sai-chinnam/bloody-nix/actions/workflows/ci.yml/badge.svg" alt="CI" />
  </a>
  <a href="https://shanmukha-sai-chinnam.github.io/bloody-nix/">
    <img src="https://img.shields.io/badge/demo-bloody--nix-9e0014?style=flat" alt="Live Page" />
  </a>
</p>

## Status

| Phase | Scope | Status |
|---|---|---|
| Phase 1 | Easy `libutil` (18 / 18 files · 3,136 C++ lines) | Complete · 61 / 61 tests passing |
| Phase 2 | Local check script + GitHub Actions CI | Complete · CI passing |
| Phase 3 | Hashing + NAR serialization (`hash`, `nar` via `std.crypto`) | Complete · 66 / 66 tests (verified vs `nix 2.35.6`) |
| Phase 4 | Benchmarks at scale (SHA-256 & NAR vs C++/OpenSSL) | Complete · see [benchmarks](docs/benchmarks.md) |
| Phase 5 | Remaining Medium `libutil` (content-address, NAR, git, env, terminal, error, accessors, config, crypto, FS NAR, `bloody-nix-hash` CLI) | In progress · 15 ported |
| Phase 6 | High (`processes`, `async`, platforms, `libstore`, `libexpr`, `libcmd`) | Planned |

| Package | Ported Modules | Tests |
|---|---|---:|
| `nix_util` | `ansicolor`, `base16`, `base64`, `base_nix32`, `canon_path`, `checked_arithmetic`, `compression_algo`, `configuration`, `crypto`, `english`, `environment_variables`, `error`, `experimental_features`, `file_content_address`, `filename`, `fs_nar`, `git`, `hash` *(incl. BLAKE3)*, `hilite`, `json_utils`, `memory_source_accessor`, `merkle_files`, `nar`, `nar_accessor`, `nar_listing`, `pos_table`, `position`, `serialise`, `source_accessor`, `strings`, `suggestions`, `table`, `terminal`, `url`, `xml_writer` | 111 / 111 passing |
| `bloody_nix_hash` | Standalone CLI (`file`, `path`, `convert`; 339 KB release binary, zero FFI) | 13 / 13 vs `nix 2.35.6` |

Reference C++ commit: `NixOS/nix` `1e58ec10a440517a3ff81decac8d501f369ac3d6` (local sparse checkout at `upstream/nix`, git-ignored).

## Quick Start

```sh
./scripts/check.sh
blood build bloody_nix_hash.main --release -o bloody-nix-hash
./bloody-nix-hash path --type blake3 --sri ./nix-util
```

Runs `blood check`, `blood lint`, `BLOOD_TEST_VM=1 blood test --release` (VM lane for pure tests, native for host tests), and `blood test --engine native --release`.

> On NixOS-WSL with `binutils 2.46` (`ld.bfd`) + `clang 21`, default `--engine native --dev` hits a TLS link mismatch in `libblood_std`. Use `--engine vm` or `--engine native --release`.

## Docs

- [Roadmap](docs/roadmap.md) — Easy / Medium / High porting plan and line-count progress
- [Architecture](docs/architecture.md) — layout, error conventions, and intentional C++ differences
- [Benchmarks](docs/benchmarks.md) — `BaseNix32` throughput, binary size, and build speed vs `clang++ -O3`
