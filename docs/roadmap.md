# Roadmap

Progress tracked against `upstream/nix/src/libutil` at commit `1e58ec10a440517a3ff81decac8d501f369ac3d6`.

## Phases

| Phase | Scope | Status |
|---|---|---|
| Phase 1 | Easy `libutil` (`1.0`–`1.3`, 18 / 18 pure-logic files) | Done (61 / 61 tests) |
| Phase 2 | Local check runner (`scripts/check.sh`) + GitHub Actions CI | Done |
| Phase 3 | `hash.cc` + `archive.cc` NAR (`std.crypto`, verified vs `nix 2.35.6`) | Done (66 / 66 tests) |
| Phase 4 | Benchmarks at scale (SHA-256 & NAR vs C++/OpenSSL) | Done |
| Phase 5 | Remaining Medium `libutil` (CLI, config, FS, logging, compression/crypto FFI) | Planned |
| Phase 6 | High (`processes`, `async`, platform backends, `libstore`, `libexpr`, `libcmd`) | Planned |

## Easy — Pure Logic

### Done (18 / 18 files · 3,136 lines)

| Upstream File | Blood Module | Lines (C++) | Tests |
|---|---|---:|---|
| `base-n.cc` | `nix-util/base16.blood`, `nix-util/base64.blood` | 112 | `base_nix32_tests.blood`, `base64_tests.blood` |
| `base-nix-32.cc` | `nix-util/base_nix32.blood` | 73 | `base_nix32_tests.blood` |
| `canon-path.cc` | `nix-util/canon_path.blood` | 172 | `canon_path_tests.blood` |
| `checked-arithmetic.cc` | `nix-util/checked_arithmetic.blood` | 7 | `checked_arithmetic_tests.blood` |
| `compression-algo.cc` | `nix-util/compression_algo.blood` | 48 | `compression_algo_tests.blood` |
| `english.cc` | `nix-util/english.blood` | 17 | `english_tests.blood` |
| `experimental-features.cc` | `nix-util/experimental_features.blood` | 357 | `experimental_features_tests.blood` |
| `filename.cc` | `nix-util/filename.blood` | 70 | `filename_tests.blood` |
| `hilite.cc` | `nix-util/hilite.blood` | 43 | `hilite_tests.blood` |
| `json-utils.cc` | `nix-util/json_utils.blood` | 111 | `json_utils_tests.blood` |
| `pos-table.cc` | `nix-util/pos_table.blood` | 51 | `pos_table_tests.blood` |
| `position.cc` | `nix-util/position.blood` | 155 | `position_tests.blood` |
| `serialise.cc` *(wire framing)* | `nix-util/serialise.blood` | 709 | `serialise_tests.blood` |
| `strings.cc` | `nix-util/strings.blood` | 164 | `strings_tests.blood` |
| `suggestions.cc` | `nix-util/suggestions.blood` | 112 | `suggestions_tests.blood` |
| `table.cc` | `nix-util/table.blood` | 38 | `table_tests.blood` |
| `url.cc` | `nix-util/url.blood` | 800 | `url_tests.blood` |
| `xml-writer.cc` | `nix-util/xml_writer.blood` | 97 | `xml_writer_tests.blood` |

All Easy pure-logic files are complete (OS FD / Boost.Coroutine2 parts of `serialise.cc` are deferred to Medium/High).

## Medium — Hashing, NAR, I/O, FFI

### Done (Phase 3 · pure Blood via `std.crypto`)

| Upstream File | Blood Module | Tests | Notes |
|---|---|---|---|
| `hash.cc` | `nix-util/hash.blood` | `hash_tests.blood` | MD5, SHA-1, SHA-256, SHA-512, SRI/Nix32/Base16/Base64, `compress_hash` (BLAKE3 deferred) |
| `archive.cc` | `nix-util/nar.blood` | `nar_tests.blood` | `nix-archive-1` dump/parse/hash over `NarNode` (FS traversal & `use-case-hack` deferred) |

### Remaining

- `file-content-address.cc`, `merkle-files.cc`, `bnix-hash` CLI wrapper
- `archive.cc`, `nar-listing.cc`, `nar-accessor.cc`, `nar-cache.cc`, `fs-sink.cc`
- `args.cc`, `configuration.cc`, `config-global.cc`, `environment-variables.cc`
- `file-system.cc`, `file-descriptor.cc`, `source-accessor.cc`, `memory-source-accessor.cc`, `posix-source-accessor.cc`
- `error.cc`, `system-error.cc`, `logging.cc`, `terminal.cc`, `tee-logger.cc`, `git.cc`
- `compression.cc`, `tarfile.cc`, `crypto.cc` (external C libs / FFI)

## High — OS, Concurrency, Upper Layers

- `processes.cc`, `signals.cc`, `users.cc`, `unix-domain-socket.cc`, `thread-pool.cc`, `async/`
- Platform backends: `linux/`, `darwin/`, `freebsd/`, `windows/`
- `libstore`, `libexpr`, `libcmd` / `nix` CLI
