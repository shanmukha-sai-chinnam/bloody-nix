<p align="center">
  <img src="docs/assets/bloody-nix-logo.jpg" alt="bloody-nix logo" width="220" />
</p>

<h1 align="center">🩸 bloody-nix</h1>

<p align="center">
  An incremental port of <a href="https://github.com/NixOS/nix">Nix</a> (C++) to <a href="https://github.com/anomalyco/blood">Blood</a>.<br/>
  <sub>Ported with <a href="https://antigravity.google/">Antigravity 2.x</a> · Helium</sub>
</p>

<p align="center">
  <a href="https://github.com/shanmukha-sai-chinnam/bloody-nix/actions/workflows/ci.yml">
    <img src="https://github.com/shanmukha-sai-chinnam/bloody-nix/actions/workflows/ci.yml/badge.svg" alt="CI" />
  </a>
  <a href="https://shanmukha-sai-chinnam.github.io/bloody-nix/">
    <img src="https://img.shields.io/badge/demo-bloody--nix-9e0014?style=flat" alt="Live Page" />
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/license-LGPL--2.1--or--later-4c1?style=flat" alt="License" />
  </a>
</p>

## Status

| Phase | Scope | Status |
|---|---|---|
| Phase 1 | Easy `libutil` (18 / 18 files · 3,136 C++ lines) | Complete · 61 / 61 baseline |
| Phase 2 | Local check runner + GitHub Actions CI | Complete · CI passing |
| Phase 3 | Hashing + NAR (`hash`, `nar` via `std.crypto` + `std.hash.Blake3`) | Complete · verified vs `nix 2.35.6` |
| Phase 4 | Benchmarks vs `clang++ -O3` + OpenSSL 3.5.9 | Complete · see [benchmarks](docs/benchmarks.md) |
| Phase 5 | Medium `libutil` + `bloody-nix-hash` CLI (25 units ported) | Complete · 145 / 145 tests |
| Phase 6 | 6.1–6.6 `nix_util` (`80`) · `nix_util_os` (`3`) · `nix_store` (`44`) · `nix_store_os` (`8`) · `nix_expr` (`23`) · `bloody-nix-eval` | 158 modules · 378 / 378 tests |

| Package | Contents | Verification |
|---|---|---|
| `nix_util` | 80 modules (`64/64` top-level `.cc`-backed + `async_util`, `cgroup`, `memory_source_accessor_json` + `alignment`, `ansicolor`, `chunked_vector`, `closure`, `lru_cache`, `memo`, `pool`, `pos_idx`, `repair_flag`, `sort`, `split`, `topo_sort`, `with_top`): see [roadmap](docs/roadmap.md) for the full 1-to-1 inventory against `upstream/nix/src/libutil` | 219 / 219 passing |
| `nix_util_os` | Tier C FFI-isolated crate (`std.os.DirFd` / `std.os.Fd` / `std.os.Libc`): `file_system_at`, `stream_descriptor`, `linux_namespaces` (keeps `nix_util` 100% zero C FFI) | included in suite |
| `nix_store` | Zero-FFI `libstore` crate (`44` modules): `store_path`, `content_address`, `store_dir_config`, `path_info`, `nar_info`, `derivations`, `output_specs`, `store_reference`, `downstream_placeholder`, `realisation`, `build_result`, `path_references`, `path_with_outputs`, `names`, `references`, `derived_path_map`, `common_protocol`, `export_import`, `make_content_addressed`, `worker_protocol`, `worker_protocol_connection`, `binary_cache_store`, `local_binary_cache_store`, `serve_protocol`, `serve_protocol_connection`, `machines`, `indirect_root_store`, `local_gc`, `store_registration`, `store_db`, `store_closure`, `s3_url`, `s3_binary_cache_store`, `local_fs_store`, `profiles`, `derived_path`, `named_key`, `outputs_query`, `remote_fs_accessor`, `restricted_store`, `nar_info_disk_cache`, `local_overlay_store`, `http_binary_cache_store`, `dummy_store` | included in suite |
| `nix_store_os` | Tier C FFI-isolated crate (`std.sys.Unix` + `std.os.Libc` + pure-Blood `bsqlite`): `uds_remote_store` (live `nix-daemon` RPC: handshake v1.38, `IsValidPath`, `QueryPathInfo`, `QueryValidPaths`, `AddTempRoot`, `NarFromPath`), `path_locks` (`flock(2)` advisory locking), `posix_fs_canonicalise` (`0444`/`0555` + `mtime=1`), `optimise_store` (`.links/` hard-link dedup), `sqlite_helpers` (shared `bsqlite` cell decoders), `sqlite_store` (real on-disk Nix `schema.sql` + `BuildTraceV3` via `bsqlite`, zero C FFI), `nar_info_disk_cache_sqlite` (on-disk `binary-cache-v8.sqlite` via `bsqlite`, zero C FFI), `eval_cache_sqlite` (on-disk `eval-cache-v6` `Attributes` via `bsqlite`, zero C FFI) | included in suite |
| `nix_expr` | Zero-FFI `libexpr` crate (`23` modules): `search_path`, `symbol_table`, `print_literal`, `attr_path`, `lexer`, `value`, `eval_core`, `string_context`, `ast`, `parser`, `thunk_eval` (memoized lazy thunks + blackholes + shared env arena + real lazy `tryEval`), `json_value`, `diagnose`, `function_trace`, `eval_profiler`, `eval_profiler_settings`, `eval_settings`, `value_to_xml`, `eval_error`, `paths`, `print_ambiguous`, `eval_cache`, `get_drvs` (verified vs `nix eval` & `builtins.toXML`) | included in suite |
| `bloody_nix_hash` | Standalone CLI (`file`, `path`, `convert`; 376 KB release binary, zero C FFI) | 13 / 13 exact matches vs `nix 2.35.6` (MD5, SHA-1, SHA-256, SHA-512, BLAKE3) |
| `bloody_nix_eval` | Standalone CLI (`--expr`, `--file`, `--json`, `--version`; zero C FFI, lazy `thunk_eval` VM) | Verified vs `nix eval` (`nix 2.35.6`, `250/250` diff fuzz) |
| `bloody_nix_store` | Standalone CLI (`ping`, `is-valid`, `path-info [--json]`, `query-valid-paths [--substitute]`, `nar-hash [--type]`; live `nix-daemon` RPC) | Exact field-for-field JSON + NAR hash match vs `nix 2.35.6` |

Reference C++ commit: `NixOS/nix` `1e58ec10a440517a3ff81decac8d501f369ac3d6`.

## Quick Start

```sh
nix-shell                       # optional reproducible dev shell (sqlite, qemu, gdb, socat, ...)
./scripts/check.sh              # check, lint, VM + native tests, CLI smoke, golden/diff suite, docs
./scripts/check.sh --sanitizers # also run --guard, --ubsan, and --asan
./scripts/test_suite.sh --fuzz  # golden, negative-span, differential vs nix, lib/*.nix, --fuzz
./scripts/bench.sh              # build time, CLI throughput, and peak RSS
blood build bloody_nix_hash.main --release -o dist/bloody-nix-hash
./dist/bloody-nix-hash path --type blake3 --sri ./crates/nix-util
```

`scripts/check.sh` runs `blood check`, `blood lint`, `BLOOD_TEST_VM=1 blood test --release` (VM lane for pure tests, native for host tests), `blood test --engine native --release`, builds and smoke-tests `bloody-nix-hash` and `bloody-nix-eval`, runs `./scripts/test_suite.sh` (golden, negative-span, and differential tests vs `nix 2.35.6`), and validates `docs/` assets and module counts.

> On NixOS-WSL (`ld.bfd` binutils `2.46` + `clang 21`), bare `blood test` (`--engine native --dev`) hits a TLS link mismatch in `libblood_std`. Use `./scripts/check.sh` or `--release`.

## Docs

- [Roadmap](docs/roadmap.md) — phase plan, C++ line counts, and remaining modules
- [Architecture](docs/architecture.md) — layout, conventions, and intentional C++ differences
- [Language & Store Specs](spec/syntax.md) — Nix syntax subset and [store path / NAR / `.drv` rules](spec/store-paths.md)
- [Testing](tests/README.md) — golden, negative-span, differential, fuzz, and benchmark layers
- [Benchmarks](docs/benchmarks.md) — `BaseNix32`, SHA-256, and NAR performance vs C++/OpenSSL
- [AGENTS.md](AGENTS.md) — porting rules, Blood `0.0.23` gotchas, and `.agents/` skills/hooks

## License

`bloody-nix` is licensed under the [GNU Lesser General Public License v2.1 or later](LICENSE) (`LGPL-2.1-or-later`), matching upstream [NixOS/nix](https://github.com/NixOS/nix) (`1e58ec10a440517a3ff81decac8d501f369ac3d6`). See [SECURITY.md](SECURITY.md) for reporting issues.
