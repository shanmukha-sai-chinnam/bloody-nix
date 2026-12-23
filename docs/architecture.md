# Architecture

## Layout

```text
bloody-nix/
├── workspace.blood
├── README.md
├── .github/workflows/
│   ├── ci.yml
│   └── pages.yml
├── scripts/check.sh
├── docs/
│   ├── .nojekyll
│   ├── index.html
│   ├── assets/bloody-nix-logo.svg
│   ├── architecture.md
│   ├── benchmarks.md
│   └── roadmap.md
└── nix-util/
    ├── package.blood
    ├── lib.blood
    ├── ansicolor.blood
    ├── base16.blood
    ├── base64.blood
    ├── base_nix32.blood
    ├── canon_path.blood
    ├── checked_arithmetic.blood
    ├── compression_algo.blood
    ├── configuration.blood
    ├── english.blood
    ├── environment_variables.blood
    ├── error.blood
    ├── experimental_features.blood
    ├── file_content_address.blood
    ├── filename.blood
    ├── git.blood
    ├── hash.blood
    ├── hilite.blood
    ├── json_utils.blood
    ├── memory_source_accessor.blood
    ├── merkle_files.blood
    ├── nar.blood
    ├── nar_accessor.blood
    ├── nar_listing.blood
    ├── pos_table.blood
    ├── position.blood
    ├── serialise.blood
    ├── source_accessor.blood
    ├── strings.blood
    ├── suggestions.blood
    ├── table.blood
    ├── terminal.blood
    ├── url.blood
    ├── xml_writer.blood
    └── *_tests.blood
```

## Conventions

- One upstream unit maps to one snake_case `.blood` module with a sibling `*_tests.blood`.
- Every module cites its upstream `src/libutil/` source in a header comment.
- Malformed input returns typed Blood errors (`FormatError`, `BadCanonPath`) instead of throwing exceptions or hitting `assert`.
- Unit tests port assertions from `src/libutil-tests/` and cross-check hash encodings against `nix hash convert`.

## Intentional Differences from C++

| Module | C++ Behavior | Blood Behavior |
|---|---|---|
| `base16.decode` | `assert`s even length | Fails with `FormatErrorKind.OddLength` |
| `base_nix32.encoded_len(0)` | `size_t` underflow on `0 * 8 - 1` | Returns `0` |
| `base_nix32.encode` / `decode` | Unchecked `8 - j` shift when `j == 0` | Guards `j == 0` to prevent `u8` shift-by-8 trap |
| `canon_path.pop` / `remove_prefix` | `assert` on root / non-prefix | Fails with `BadCanonPathKind.IsRoot` / `.NotWithin` |
| `canon_path.parse` / `parse_from` | Checks NUL bytes after canonicalizing | Checks NUL bytes first; reports exact byte index `at` |
| `canon_path` `canon_bytes` | Erases from `std::string` buffer | Tracks `(start, end)` slice stack (`O(1)` pop, single output alloc) |
| `suggestions.format_plain` / `format_ansi` | Wraps in ANSI codes + `filterANSIEscapes` | Both `format_plain` and `format_ansi` ported (reusing `ansicolor` + `terminal`) |
| `table.format_table` | `assert`s uniform row widths | Fails with `TableError.RaggedRow` |
| `hilite.hilite_matches` | Takes `boost::smatch` regex matches | Takes byte `Span { start, len }` ranges |
| `xml_writer.XmlWriter` | `assert`s open/unclosed state | Fails with `XmlError.AlreadyClosed` / `.NoOpenElement` |
| `position.Origin.File` | Reads via `SourcePath::readFile()` | Carries optional inline content until FS accessors exist |
| `pos_table.PosTable` | Uses `Sync<...>` mutex + `LRUCache`; empty origins collide on `emplace` | Single-threaded `Map<u64, Vec<u64>>`; empty origins advance offset by 1 with overflow guards |
| `strings` | `StringViewHash`, `basic*` container templates | Omitted (C++-only) |
| `json_utils` | `ptrToOwned`, rvalue `= delete`, `adl_serializer<optional>` | Omitted (`std.Json` handles `Option<T>`) |
| `filename` | `FilenameView`, `""_filename`, `fromStringAsserting` | Omitted (`str` borrows natively; `parse` returns `BadFilename`) |
| `xml_writer` | `XMLOpenElement` RAII guard | Omitted (use `defer` in Blood) |
| `checked_arithmetic` | `Checked<T>` template wrapper | Free functions for `i64` / `u64` |
| `experimental_features` | `operator<<`, `json_avoids_null` specialization | Omitted (C++-only; use `show_feature`); concise descriptions |
| `serialise` | `FdSink`/`FdSource`/`Buffered*`/`Tee*`/`SizedSource`/`LengthSource`/`Lambda*`/`ChainSource`/`EnsureRead`/`sourceToSink`/`sinkToSource` | Deferred (OS FDs / Boost.Coroutine2); wire framing + `FramedWriter`/`decode_framed` ported |
| `url` | Boost.URL error text, `operator<<`, Windows drive-letter paths, warning logs | Typed `BadUrlKind`; Unix paths; pure RFC 3986 parser + `fix_git_url` + `parse_url_relative` |
| `hash` | `HashSink` streaming, `Hash::random`, `xpSettings` gating | Uses Blood `std.crypto.{md5,sha1,sha256,sha512}` + `std.hash.Blake3` (zero FFI, infallible `hash_bytes`/`hash_str`); `parse_any_returning_format` checks `:` before `-` and rejects `AlgoMismatch` |
| `nar` | OS filesystem traversal (`dumpPath(fs::path)`), macOS `use-case-hack` | Pure `nix-archive-1` dump/parse/hash over `NarNode` with zero-copy parser cursor and `TrailingBytes` rejection |
| `file_content_address` | OS `SourcePath` / `FileSystemObjectSink` overloads | In-memory `NarNode` dispatch for `flat`, `nar`, and `git` |
| `nar_listing` | `SourceAccessor` overloads | Zero-copy `parse_nar_listing` (records `file_size`/`nar_offset`, rejects `TrailingBytes`), `list_nar_deep`/`shallow` |
| `merkle_files` | `DirectorySink` abstract class | `Mode`, `decode_mode`, `mode_octal`, `TreeEntry` |
| `git` | OS `SourcePath` / `DirectorySink` overloads | Blob/tree dump, parse (rejects `DuplicateEntry`), hash, `convert_mode`, `parse_ls_remote_line` over `NarNode` |
| `environment_variables` | Mutates process-global `environ` (`setEnv`/`unsetEnv`/`clearEnv`/`replaceEnv`) | Reads via `std.sys.Env` capability; mutation adapted to pure `std.sys.EnvMap` helpers (`clear_env_map`, `replace_env_map`) |
| `terminal` | Static `cached[2]`, global `Sync<winsize>` cache, `ptsname_r`, full `widechar_width.h` | Live `should_ansi` evaluation for capability testing; direct `std.sys.Tty.winsize(fd)`; `getPtsName` deferred; compact Unicode 16 width ranges |
| `error` / `system-error` | `BaseError` exception hierarchy, `throwClone`, `handleExceptions`, `panic`, `unreachable`, `errno`/`WinError`, by-value `tracesSeen` bug in `printSkippedTracesMaybe` | Typed `ErrorInfo`/`ErrorKind`/`SystemError` (`std.sys.IoKind`); `mut seen` actually clears duplicate set after `>5` omitted frames as documented; `_NIX_EVAL_SHOW_UNKNOWN_LOCATIONS` passed via `ErrorFormatOpts` |
| `source_accessor` | Virtual base class, atomic `number`, `enable_shared_from_this`, `OsCanonPath` errors | Shared value types (`FileType`, `Stat`, `DirEntry`, `AccessorError`, `PathDisplay`) for concrete accessors |
| `memory_source_accessor` | Separate `fso::VariantT`, `MemorySink` callbacks, JSON characterization glue | Reuses sorted `nix_util.nar.NarNode` directly (zero-copy `hash_path`); `create_*_strict` preserve already-exists errors; `resolve_symlinks` depth limit 1024 |
| `nar_accessor` | `seekableGetNarBytes(path \| fd)` OS wrappers | Backing NAR byte buffer + metadata-only `NarListing` modes; overflow-guarded range reads; consistent `show_path` errors |
| `configuration` | `config-global.cc` singleton, `Args` flag bridge, FS `include` expansion, `created == 123` sentinel | `parse_config_directives` emits typed `Assign`/`Include`; `Config` supports aliases, `extra-` append, `experimental-features` first pass, `NIX_PATH` skip, `to_key_value` |
| `crypto` | OpenSSL `EVP_PKEY` virtual classes, nlohmann JSON | Blood `std.crypto.ed25519` (zero FFI); preserves seed/public-key mismatch check (arXiv:2308.15009) + named `name:base64` helpers |
| `fs_nar` / `bloody-nix-hash` | C++ `dumpPath(fs::path)` + `nix hash` | Recursive `std.sys.Fs` traversal + 339 KB pure-Blood CLI verified 13/13 against `nix 2.35.6` |

## Toolchain Notes

- Verified with Blood `0.0.19 (#5e13f0cd)` on NixOS-WSL (`nix 2.35.6`, `clang 21.1.8`, `glibc 2.44`, `binutils 2.46`).
- Run tests with `blood test --engine vm` or `blood test --engine native --release` (avoid default `--engine native --dev` until `ld.bfd` TLS mismatch is resolved or `lld` is used).
- Verify before finishing any change: `blood check && blood lint && blood test --engine vm && blood test --engine native --release`.
