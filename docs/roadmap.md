# Roadmap

Progress tracked against `upstream/nix/src/libutil` at commit `1e58ec10a440517a3ff81decac8d501f369ac3d6`.

## Phases

| Phase | Scope | Status |
|---|---|---|
| Phase 1 | Easy `libutil` (`1.0`–`1.3`, 18 / 18 pure-logic files) | Done (61 / 61 tests) |
| Phase 2 | Local check runner (`scripts/check.sh`) + GitHub Actions CI | Done |
| Phase 3 | `hash.cc` + `archive.cc` NAR (`std.crypto`, verified vs `nix 2.35.6`) | Done (66 / 66 tests) |
| Phase 4 | Benchmarks at scale (SHA-256 & NAR vs C++/OpenSSL) | Done |
| Phase 5 | Remaining Medium `libutil` (content-address, NAR, git, env, terminal, error, accessors, config, crypto, FS NAR, `bloody-nix-hash` CLI) | In progress (15 done · 111 / 111 tests) |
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

### Done (Phase 3 & 5 · pure Blood)

| Upstream File | Blood Module | Tests | Notes |
|---|---|---|---|
| `hash.cc` | `nix-util/hash.blood` | `hash_tests.blood` | MD5, SHA-1, SHA-256, SHA-512, **BLAKE3** (`std.hash.Blake3`), SRI/Nix32/Base16/Base64, `compress_hash` (infallible) |
| `archive.cc` | `nix-util/nar.blood` | `nar_tests.blood` | `nix-archive-1` dump/parse/hash over `NarNode`, zero-copy parser (FS traversal & `use-case-hack` deferred) |
| `file-content-address.cc` | `nix-util/file_content_address.blood` | `file_content_address_tests.blood` | `flat`, `nar`, `git` ingestion & serialization over `NarNode` |
| `nar-listing.cc` | `nix-util/nar_listing.blood` | `nar_listing_tests.blood` | Deep/shallow listings + `parse_nar_listing` recording exact `file_size`/`nar_offset` |
| `merkle-files.cc` | `nix-util/merkle_files.blood` | `git_tests.blood` | `Mode`, `decode_mode`, `mode_octal`, `TreeEntry` |
| `git.cc` | `nix-util/git.blood` | `git_tests.blood` | Blob/tree dump, parse, hash, `parse_ls_remote_line` (verified vs `git` CLI) |
| `ansicolor.hh` *(22 lines)* | `nix-util/ansicolor.blood` | `error_tests.blood`, `suggestions_tests.blood` | All 10 `ANSI_*` SGR constants |
| `environment-variables.cc` *(44 lines)* | `nix-util/environment_variables.blood` | `environment_variables_tests.blood` | `std.sys.Env` read wrappers + pure `EnvMap` helpers (`Env.Test` isolated) |
| `terminal.cc` *(259 lines)* | `nix-util/terminal.blood` | `terminal_tests.blood` | `is_tty`, `is_output_a_real_terminal`, `should_ansi`, `filter_ansi_escapes`, `strip_ansi_escapes`, `char_width_utf8`, `get_window_size` |
| `error.cc` *(528 lines)*, `system-error.cc` *(51 lines)* | `nix-util/error.blood` | `error_tests.blood` | `Verbosity`, `Trace`, `ErrorInfo`, `print_code_lines`, `show_error_info`, `ErrorKind`, `SystemError` (`std.sys.IoKind`) |
| `source-accessor.cc` *(144 lines)* | `nix-util/source_accessor.blood` | `memory_source_accessor_tests.blood` | `SymlinkResolution`, `FileType`, `Stat`, `DirEntry`, `AccessorError`, `PathDisplay`, `nar_node_stat` |
| `memory-source-accessor.cc` *(296 lines)* | `nix-util/memory_source_accessor.blood` | `memory_source_accessor_tests.blood` | In-memory accessor over sorted `NarNode`, strict create, `resolve_symlinks`, `empty_directory`, `hash_path` |
| `nar-accessor.cc` *(185 lines)* | `nix-util/nar_accessor.blood` | `nar_accessor_tests.blood` | `NarAccessor` over `NarListing` + backing NAR byte buffer with overflow-guarded range reads |
| `configuration.cc` *(593 lines)* | `nix-util/configuration.blood` | `configuration_tests.blood` | `parse_config_directives`, `Config`, aliases, `extra-` append, typed parsers, precedence (`experimental-features` first, `NIX_PATH` guard), `to_key_value` |
| `crypto.cc` *(257 lines)* | `nix-util/crypto.blood` | `crypto_tests.blood` | Ed25519 via `std.crypto.ed25519` (zero FFI), seed/public-key mismatch guard (arXiv:2308.15009), named `name:base64` format |
| `archive.cc` *(OS traversal)* | `nix-util/fs_nar.blood` | CLI parity vs `nix 2.35.6` | Recursive `std.sys.Fs.lstat`/`list`/`read`/`read_link` → sorted `NarNode`, `hash_fs_file`, `hash_fs_path` |
| `nix hash` CLI | `bloody-nix-hash/main.blood` | 13 / 13 vs `nix 2.35.6` | Standalone 339 KB release binary: `file`, `path`, `convert` (`md5`/`sha1`/`sha256`/`sha512`/`blake3`) |

### Remaining

- `nar-cache.cc`, `fs-sink.cc`
- `args.cc`, `config-global.cc`
- `file-system.cc`, `file-descriptor.cc`, `posix-source-accessor.cc`
- `logging.cc`, `tee-logger.cc`
- `compression.cc` (`std.compress.zstd`), `tarfile.cc`

## High — OS, Concurrency, Upper Layers

- `processes.cc`, `signals.cc`, `users.cc`, `unix-domain-socket.cc`, `thread-pool.cc`, `async/`
- Platform backends: `linux/`, `darwin/`, `freebsd/`, `windows/`
- `libstore`, `libexpr`, `libcmd` / `nix` CLI
