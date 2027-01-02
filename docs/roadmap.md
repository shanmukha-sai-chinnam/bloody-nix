# Roadmap

Progress tracked against `upstream/nix/src/libutil` at commit `1e58ec10a440517a3ff81decac8d501f369ac3d6`.

## Phases

| Phase | Scope | Status |
|---|---|---|
| Phase 1 | Easy `libutil` (18 / 18 pure-logic files · 3,136 C++ lines) | Done |
| Phase 2 | Local check runner (`scripts/check.sh`) + GitHub Actions CI | Done |
| Phase 3 | `hash.cc` (incl. BLAKE3) + `archive.cc` NAR (verified vs `nix 2.35.6`) | Done |
| Phase 4 | Benchmarks vs `clang++ -O3` + OpenSSL 3.5.9 | Done |
| Phase 5 | Medium `libutil` + `bloody-nix-hash` CLI (25 units ported) | Done (145 / 145 tests) |
| Phase 6 | 6.1–6.6 `nix_util` (`86`) · `nix_util_os` (`12`) · `nix_store` (`44`) · `nix_store_os` (`10`) · `nix_expr` (`24`) · `nix_builder` (`5`) · `nix_fetchers` (`6`) · `bloody-nix-eval` | 187 modules (458 / 458 tests) |
| Phase A | Store engine, pure-Blood `bsqlite` DBs, OS layer, GC & live daemon RPC | Complete (raw sandbox syscalls in Phase C) |
| Phase B | Full lazy evaluator (`thunk_eval`), `StringContext`, multi-output/`__structuredAttrs` drvs, `import`, floats | Complete (B.1–B.6 done; nightly `--tsan` post-`v0.5.0`) |
| Phase C | Sandboxed Linux builder (`crates/nix-builder`, namespaces, FODs, ref scan, atomic promote) | C.1–C.3 done (unpriv kernel `clone`/`pivot_root` shim optional) |
| Phase D | Fetchers, lockfiles & signed binary cache client (`crates/nix-fetchers`, `nar-bridge`, `castore`) | Complete (zero C FFI; TCP/TLS wrapper optional) |
| Phase E | Declarative OS modules & atomic generations (`crates/bloody-switch`, `os/modules/`) | Complete |
| Phase F | Minimal bootable OS (`crates/bloody-init`, `os/pkgs/`, `os/targets/`, `scripts/build_rootfs.sh`) | Complete (WSL2 tarball + QEMU rootfs/initramfs) |
| Phase G | Self-hosting verification (rebuilds all 6 binaries identically) & OS E2E suite (`tests/os/run.sh`) | Complete (WSL2, QEMU & self-hosting) |
| Phase H | Working BloodyOS userland, `fetch-cache`, 13-op `daemon_server` & 29-cmd `bloody-coreutils` | Complete |
| Phase I | Native Blood config (`--native`), JSON config (`--json`), `.bloody-units/` cache, `diff`/reload & benchmarks | Complete |
| Phase J | Vanilla base OS (`--reload` IPC, 20-op writable `daemon_server` incl. `BuildDerivation`, stdin/POSIX `bloody-coreutils`, `unshare`+`pivot_root` sandbox) | Complete |
| Wave K | Pure-Blood `pkg/regex` (`nix_util.regex_util`), `builtins.match`/`split`, `grep -E`/`-i`/`-v`/`-n`, `std.MmapTable` store index benchmark | Complete |
| Wave L | Pure-Blood `pkg/tar` writer, `pkg/zip`, `pkg/git` (`git_fetcher`), unified `archive_fetcher`, `bloody-nix-store fetch-archive` / `fetch-git` | Complete |
| M1–M3 | Focused finish: Nix lang core (`NIX_PATH`, primops, `functional/lang/`), eval→build OS loop, pure-Blood rootfs shrink (no `nixpkgs`) | Complete |

## Easy — Pure Logic (18 / 18 files · 3,136 C++ lines)

| Upstream File | Blood Module | C++ Lines | Tests |
|---|---|---:|---|
| `base-n.cc` | `crates/nix-util/base16.blood`, `crates/nix-util/base64.blood` | 112 | `base_nix32_tests.blood`, `base64_tests.blood` |
| `base-nix-32.cc` | `crates/nix-util/base_nix32.blood` | 73 | `base_nix32_tests.blood` |
| `canon-path.cc` | `crates/nix-util/canon_path.blood` | 172 | `canon_path_tests.blood` |
| `checked-arithmetic.cc` | `crates/nix-util/checked_arithmetic.blood` | 7 | `checked_arithmetic_tests.blood` |
| `compression-algo.cc` | `crates/nix-util/compression_algo.blood` | 48 | `compression_algo_tests.blood` |
| `english.cc` | `crates/nix-util/english.blood` | 17 | `english_tests.blood` |
| `experimental-features.cc` | `crates/nix-util/experimental_features.blood` | 357 | `experimental_features_tests.blood` |
| `filename.cc` | `crates/nix-util/filename.blood` | 70 | `filename_tests.blood` |
| `hilite.cc` | `crates/nix-util/hilite.blood` | 43 | `hilite_tests.blood` |
| `json-utils.cc` | `crates/nix-util/json_utils.blood` | 111 | `json_utils_tests.blood` |
| `pos-table.cc` | `crates/nix-util/pos_table.blood` | 51 | `pos_table_tests.blood` |
| `position.cc` | `crates/nix-util/position.blood` | 155 | `position_tests.blood` |
| `serialise.cc` *(wire framing)* | `crates/nix-util/serialise.blood` | 709 | `serialise_tests.blood` |
| `strings.cc` | `crates/nix-util/strings.blood` | 164 | `strings_tests.blood` |
| `suggestions.cc` | `crates/nix-util/suggestions.blood` | 112 | `suggestions_tests.blood` |
| `table.cc` | `crates/nix-util/table.blood` | 38 | `table_tests.blood` |
| `url.cc` | `crates/nix-util/url.blood` | 800 | `url_tests.blood` |
| `xml-writer.cc` | `crates/nix-util/xml_writer.blood` | 97 | `xml_writer_tests.blood` |

OS FD and Boost.Coroutine2 stream classes from `serialise.cc` are deferred to Medium/High.

## Medium — Hashing, NAR, Accessors, Crypto, CLI

### Done (Phase 3 & 5 · zero C FFI)

| Upstream File | Blood Module | C++ Lines | Tests / Verification |
|---|---|---:|---|
| `hash.cc` | `crates/nix-util/hash.blood` | 559 | `hash_tests.blood` (MD5, SHA-1, SHA-256, SHA-512, BLAKE3, `AlgoMismatch`) |
| `archive.cc` | `crates/nix-util/nar.blood`, `crates/nix-util/fs_nar.blood` | 334 | `nar_tests.blood`, `fs_nar_tests.blood` + CLI parity vs `nix 2.35.6` (`use-case-hack` deferred) |
| `file-content-address.cc` | `crates/nix-util/file_content_address.blood` | 115 | `file_content_address_tests.blood` (`flat`, `nar`, `git`) |
| `nar-listing.cc` | `crates/nix-util/nar_listing.blood` | 201 | `nar_listing_tests.blood` (zero-copy offsets, `TrailingBytes` rejection) |
| `merkle-files.cc` | `crates/nix-util/merkle_files.blood` | 7 | `git_tests.blood` |
| `git.cc` | `crates/nix-util/git.blood` | 225 | `git_tests.blood` (verified vs `git` CLI; `DuplicateEntry`, `convert_mode`) |
| `ansicolor.hh` | `crates/nix-util/ansicolor.blood` | 22 | `error_tests.blood`, `suggestions_tests.blood` |
| `environment-variables.cc` | `crates/nix-util/environment_variables.blood` | 44 | `environment_variables_tests.blood` (`std.sys.Env.Test` isolated) |
| `terminal.cc` | `crates/nix-util/terminal.blood` | 259 | `terminal_tests.blood` (`std.sys.Stdio.Capture` isolated) |
| `error.cc`, `system-error.cc` | `crates/nix-util/error.blood` | 579 | `error_tests.blood` |
| `source-accessor.cc` | `crates/nix-util/source_accessor.blood` | 144 | `memory_source_accessor_tests.blood` |
| `memory-source-accessor.cc` | `crates/nix-util/memory_source_accessor.blood` | 296 | `memory_source_accessor_tests.blood` |
| `nar-accessor.cc` | `crates/nix-util/nar_accessor.blood` | 185 | `nar_accessor_tests.blood` |
| `configuration.cc` | `crates/nix-util/configuration.blood` | 593 | `configuration_tests.blood` |
| `crypto.cc` | `crates/nix-util/crypto.blood` | 257 | `crypto_tests.blood` (RFC 8032 Ed25519 Test Vector 1 + mismatch guard) |
| `nix hash` CLI | `crates/bloody-nix-hash/main.blood` | — | 13 / 13 vs `nix 2.35.6` + 8 adversarial CLI checks (376 KB binary) |
| `config-global.cc` | `crates/nix-util/config_global.blood` | 76 | `config_global_tests.blood` (`GlobalConfig` registry, `unknown_settings`, newline guard) |
| `nar-cache.cc` | `crates/nix-util/nar_cache.blood` | 85 | `nar_cache_tests.blood` (in-memory `Hash -> NarAccessor` cache) |
| `logging.cc`, `tee-logger.cc` | `crates/nix-util/logging.blood` | 656 | `logging_tests.blood` (exact wire IDs, `@nix` JSON lines, `MemoryLogger`, `TeeLogger`) |
| `args.cc` | `crates/nix-util/args.blood` | 711 | `args_tests.blood` (`parse_shebang_content`, `expand_compound_flags`, `Completion`, `needs_completion`) |
| `compression.cc` | `crates/nix-util/compression.blood` | 530 | `compression_tests.blood` (zero-FFI `none`/`gzip`/`zstd` + `.nar.zst` round-trip) |
| `fs-sink.cc` | `crates/nix-util/fs_sink.blood` | 333 | `fs_sink_tests.blood` (zero-FFI `std.sys.Fs` `RestoreSink`, `RegularFileSink`, `NullFileSystemObjectSink`, `copyRecursive`) |
| `file-descriptor.cc` | `crates/nix-util/file_descriptor.blood` | 313 | `file_descriptor_tests.blood` (zero-FFI `read_full`, `read_line`, `write_full`, `drain_fd`, `copy_fd_range`, `open_null_fd`) |
| `file-system.cc` | `crates/nix-util/file_system.blood` | 700 | `file_system_tests.blood` (zero-FFI `base_name_of`, `is_in_dir`, `canon_path`, `abs_path`, `replace_symlink`, `recursive_sync`, `copy_file`, `delete_path`) |
| `posix-source-accessor.cc` | `crates/nix-util/posix_source_accessor.blood` | 1,009 | `posix_source_accessor_tests.blood` (zero-FFI directory/file/symlink roots, `SymlinkNotAllowed`, NAR hash match) |
| `tarfile.cc` | `crates/nix-util/tarfile.blood` | 313 | `tarfile_tests.blood` (zero-FFI USTAR/PAX/GNU `@LongLink`, `..`/abs rejection, hardlinks, `.tar.gz`) |

## Phase 6 — Subphases & Exhaustive Gap Inventory

Ground truth against `upstream/nix/src/libutil`: **`64` top-level `.cc` files** (`64` covered by Blood modules; `0` remaining), **`42` header-only `.hh` files**, and **`8` source subdirs** (`async/`, `linux/`, `unix/`, `darwin/`, `freebsd/`, `windows/`, `memory-source-accessor/`, `widecharwidth/`).

### 6.1 — Remaining `libutil` helpers, accessors & header-only utilities *(in progress · 14 `.cc` + 11 `.hh` done)*

| Upstream File | Blood Module | C++ Lines | Tests / Verification |
|---|---|---:|---|
| `compression-settings.cc` | `crates/nix-util/compression_settings.blood` | 63 | `compression_settings_tests.blood` (`parse`/`show`, empty optional, `UsageError` msg) |
| `caching-source-accessor.cc` | `crates/nix-util/caching_source_accessor.blood` | 108 | `caching_source_accessor_tests.blood` (positive `lstat`/`read_link` cache + `invalidate_cache`) |
| `mounted-source-accessor.cc` | `crates/nix-util/mounted_source_accessor.blood` | 124 | `mounted_source_accessor_tests.blood` (deepest mount dispatch) |
| `union-source-accessor.cc` | `crates/nix-util/union_source_accessor.blood` | 114 | `union_source_accessor_tests.blood` (first-wins overlay, unioned `read_directory`) |
| `source-path.cc` | `crates/nix-util/source_path.blood` | 93 | `source_path_tests.blood` (`base_name`, `parent`, `join`, `read_file`, `hash_path`) |
| `compute-levels.cc` | `crates/nix-util/compute_levels.blood` | 45 | no-`libcpuid` fallback (`Vec.new<str>()`) |
| `os-canon-path.cc` | `crates/nix-util/os_canon_path.blood` | 144 | `os_canon_path_tests.blood` (`parse`, `from_canon_path`, `from_filename`, typed `OsCanonPathError`) |
| `os-filename.cc` | `crates/nix-util/os_filename.blood` | 46 | `os_filename_tests.blood` (`from_path`, `validate` reusing `filename`) |
| `util.cc` | `crates/nix-util/util.blood` | 349 | `util_tests.blood` (pure utilities, `SizeUnit`, `render_size`, `string2_int`, `strip_indentation`) |
| `exit.cc` | `crates/nix-util/exit.blood` | 7 | type-only (`Exit { status: i32 }`) |
| `library-versions.cc` | `crates/nix-util/library_versions.blood` | 31 | `library_versions_tests.blood` (`LibraryVersionRegistry` backed by `std.BTreeMap`) |
| `executable-path.cc` | `crates/nix-util/executable_path.blood` | 100 | `executable_path_tests.blood` (`parse`/`render`/`find_name`/`find_path`/`load`) |
| `register-library-versions.cc` | `crates/nix-util/library_versions_init.blood` | 68 | `library_versions_init_tests.blood` (pure-Blood zero-FFI component versions) |
| `current-process.cc` *(zero-FFI subset)* | `crates/nix-util/current_process.blood` | 139 | `current_process_tests.blood` (`get_pid`, `get_self_exe`, `get_max_cpu` via `cgroup`) |
| `alignment.hh` | `crates/nix-util/alignment.blood` | 28 | `alignment_tests.blood` (`u8`/`u32`/`u64`, non-power-of-two, overflow) |
| `split.hh` | `crates/nix-util/split.blood` | 38 | `split_tests.blood` (`split_prefix_to`, `split_prefix`) |
| `repair-flag.hh` | `crates/nix-util/repair_flag.blood` | 9 | type-only (`NoRepair` / `Repair`) |
| `topo-sort.hh` | `crates/nix-util/topo_sort.blood` | 68 | `topo_sort_tests.blood` (chains, DAGs, self-loops, missing refs, 2/3-node cycles) |
| `lru-cache.hh` | `crates/nix-util/lru_cache.blood` | 144 | `lru_cache_tests.blood` (`get`, `upsert`, eviction, `clear`, `size`) |
| `memo.hh` | `crates/nix-util/memo.blood` | 40 | `memo_tests.blood` (`Memo.get_or_init`, `is_initialized`) |
| `sort.hh` | `crates/nix-util/sort.blood` | 297 | `sort_tests.blood` (PeekSort stability, monotonic runs, insertion sort) |
| `with-top.hh` | `crates/nix-util/with_top.blood` | 99 | `with_top_tests.blood` (`has_value`, `transform`, `cmp_*`/`min_*` with `Top` greatest) |
| `chunked-vector.hh` | `crates/nix-util/chunked_vector.blood` | 147 | `chunked_vector_tests.blood` (single-threaded chunked storage, bounds/capacity checks) |
| `pool.hh` | `crates/nix-util/pool.blood` | 226 | `pool_tests.blood` (single-threaded pool, `with_resource`/`release`, `is_quiescent`) |
| `pos-idx.hh` | `crates/nix-util/pos_idx.blood` | 65 | `pos_idx_tests.blood` (`NO_POS`, `is_valid`, `Ord`, `Eq`, `hash_u64`) |
| `memory-source-accessor/json.cc` | `crates/nix-util/memory_source_accessor_json.blood` | 171 | `memory_source_accessor_json_tests.blood` (`NarNode`/`NarListing`/`ShallowNarListing` JSON + validation) |

All 64/64 top-level `libutil/*.cc` files are accounted for (zero-FFI `bump_memory_resource.blood` and `thread_pool.blood` are ported in `crates/nix-util/`).

Remaining header-only utility in 6.1:
- `widecharwidth/` (`1` file, `419` lines — compact subset currently in `terminal.blood`)

### 6.2 — OS & IPC primitives (Linux-first · all 4 top-level `.cc` zero-FFI subsets done)

| Upstream File | Blood Module | C++ Lines | Tests / Verification |
|---|---|---:|---|
| `users.cc` + `unix/xdg-dirs.cc` *(zero-FFI subset)* | `crates/nix-util/users.blood` | 93 + 58 | `users_tests.blood` (`get_home`, XDG/NIX dirs, `expand_tilde`, `create_nix_state_dir`) |
| `linux/cgroup.cc` *(read-only/parsers)* | `crates/nix-util/cgroup.blood` | 189 | `cgroup_tests.blood` (`parse_cgroup2_mount`, `parse_cgroups`, `parse_cgroup_stats`, `parse_cpu_max`) |
| `signals.cc` *(zero-FFI subset)* | `crates/nix-util/signals.blood` | 154 | `signals_tests.blood` (`InterruptState`, token callbacks, `std.sys.Signals.Test`) |
| `processes.cc` *(zero-FFI subset)* | `crates/nix-util/processes.blood` | 99 | `processes_tests.blood` (`status_ok`, `status_to_string`, `run_program`, `run_program_stdout`) |
| `unix-domain-socket.cc` *(zero-FFI subset)* | `crates/nix-util/unix_domain_socket.blood` | 355 | `unix_domain_socket_tests.blood` (`sun_path` guard, `pair`, `listen`/`connect`/`accept`/`peer`) |
| `unix/file-system-at.cc` + `file-system-at.hh` | `crates/nix-util-os/file_system_at.blood` | 440 + 270 | `file_system_at_tests.blood` (`std.os.DirFd` `*at`, `SymlinkNotAllowed`, `readlinkat`, `fchmod`) |

Remaining in 6.2 (deferred POSIX/`nix-util-os`):
- Deferred POSIX parts of `users.cc`, `linux/cgroup.cc`, `signals.cc`, `processes.cc`, `current-process.cc`, and `unix-domain-socket.cc` (`SCM_RIGHTS`, long-path fallback)
- `unix/` (`14` files, `2,276` lines; `xdg-dirs.cc` done), `linux/` (`6` files, `905` lines; `cgroup.cc` read-only done), `file-system-at.hh` (`270`)
- Deferred platform backends: `darwin/` (`140`), `freebsd/` (`125`), `windows/` (`1,805`)
- Deferred POSIX parts of `file-descriptor.cc` (`retryOnBlock`/`poll`, `fcntl`, `Pipe`/`SelfPipe`, `dupDescriptor`, `closeExtraFDs`, `pty` `EIO`) and `file-system.cc` (`chmod`/`chown`, `setWriteTime`, `O_TMPFILE`/`mkstemp`)

### 6.3 — Concurrency & streaming *(complete)*
- `closure.hh` (`184`) -> `crates/nix-util/closure.blood` + `closure_tests.blood` (synchronous iterative closure + cycle/dedup/sorted output)
- `async/util.cc` (`34`) -> `crates/nix-util/async_util.blood` + `async_util_tests.blood` (cancellation/interruption classification)
- `bump-memory-resource.cc` (`130`) -> `crates/nix-util/bump_memory_resource.blood` + `bump_memory_resource_tests.blood` (zero-FFI bounded arena, overflow/alignment guards)
- `thread-pool.cc` (`167`) -> `crates/nix-util/thread_pool.blood` + `thread_pool_tests.blood` (zero-FFI FIFO draining queue, `ThreadPoolShutDown`, early-abort semantics)
- `async/stream-descriptor.cc` (`47`) -> `crates/nix-util-os/stream_descriptor.blood` + `stream_descriptor_tests.blood` (linear `AutoCloseStreamFd`, `4096`-byte `drain_fd`, `read_exact_fd`, `write_all_fd`, `EINTR` retry)
- Deferred OS FD and coroutine streams from `serialise.cc`

### 6.4 — `libstore` *(zero-FFI `nix_store` crate started)*

| Upstream File | Blood Module | C++ Lines | Tests / Verification |
|---|---|---:|---|
| `path.cc` + `path.hh` | `crates/nix-store/store_path.blood` | 121 + 167 | `store_path_tests.blood` (`check_name`, `parse`, `from_hash`, `.drv`, boundary lengths) |
| `content-address.cc` | `crates/nix-store/content_address.blood` | 350 | `content_address_tests.blood` (`parse`/`render`/`opt`, `StoreReferences`, `SelfRefInText`) |
| `store-dir-config.cc` | `crates/nix-store/store_dir_config.blood` | 190 | `store_dir_config_tests.blood` (exact match `/nix/store/q790zdjk75hm2cn42nh77pqw4gbv1b88-hello.txt` vs `nix 2.35.6`) |
| `path-info.cc` | `crates/nix-store/path_info.blood` | 347 | `path_info_tests.blood` (`fingerprint`, Ed25519 `sign`/`check_signatures`, CA bypass) |
| `nar-info.cc` | `crates/nix-store/nar_info.blood` | 215 | `nar_info_tests.blood` (`.narinfo` parse/format, Ed25519 verify, `bzip2`/`unknown-deriver`, corrupt errors) |
| `derivations.cc` + `derivation/aterm.cc` | `crates/nix-store/derivations.blood` | 649 + 1,339 | `derivations_tests.blood` (byte-for-byte + `.drv` hash match vs `nix 2.35.6`) |
| `outputs-spec.cc` | `crates/nix-store/output_specs.blood` | 182 | `output_specs_tests.blood` (`*`, sorted dedup names, union/subset, `^` caret syntax) |
| `store-reference.cc` | `crates/nix-store/store_reference.blood` | 202 | `store_reference_tests.blood` (`auto`/`daemon`/`local`/path/URL + query params) |
| `downstream-placeholder.cc` | `crates/nix-store/downstream_placeholder.blood` | 96 | `downstream_placeholder_tests.blood` (`unknown_ca_output`, `unknown_derivation`, `.drv` check) |
| `realisation.cc` | `crates/nix-store/realisation.blood` | 163 | `realisation_tests.blood` (`DrvOutput` parse/render, `Realisation`, `RealisedPath`) |
| `build-result.cc` | `crates/nix-store/build_result.blood` | 241 | `build_result_tests.blood` (`ExitStatusFlags` `1`/`100`/`101`/`102`/`104`/`111`, status codecs) |
| `path-references.cc` | `crates/nix-store/path_references.blood` | 145 | `path_references_tests.blood` (`scan_bytes`, `scan_nar`, `scan_deep`) |
| `path-with-outputs.cc` | `crates/nix-store/path_with_outputs.blood` | 97 | `path_with_outputs_tests.blood` (`!` split, sorted dedup outputs, round-trip) |
| `names.cc` + `names.hh` | `crates/nix-store/names.blood` | 116 + 34 | `names_tests.blood` (`parse_drv_name`, `compare_versions`, 12/12 vs `nix 2.35.6`) |
| `references.cc` | `crates/nix-store/references.blood` | 132 | `references_tests.blood` (`RefScanSink` chunk-split, `rewrite_equal_bytes`, `masked_hash`) |
| `derived-path-map.cc` | `crates/nix-store/derived_path_map.blood` | 137 | `derived_path_map_tests.blood` (`OutputChain`, `ensure_slot`, `find_slot`, bottom-up pruning) |
| `common-protocol.cc` | `crates/nix-store/common_protocol.blood` | 153 | `common_protocol_tests.blood` (wire round-trips, `0..=14` status table, `HashMismatch`→`5`) |
| `export-import.cc` | `crates/nix-store/export_import.blood` | 97 | `export_import_tests.blood` (multi-NAR export/import stream, `EXPORT_MAGIC`, hash-change & bad-tag guards) |
| `make-content-addressed.cc` | `crates/nix-store/make_content_addressed.blood` | 84 | `make_content_addressed_tests.blood` (dependency remap, self-ref masking, deterministic CA hash) |
| `worker-protocol.hh` | `crates/nix-store/worker_protocol.blood` | 400 | `worker_protocol_tests.blood` (`WORKER_MAGIC_1/2`, `Op` table, handshake negotiation, request frames) |
| `local-binary-cache-store.cc` | `crates/nix-store/local_binary_cache_store.blood` | 162 | `local_binary_cache_store_tests.blood` (traversal guards, atomic `put`/`get`, `.narinfo` store, hash listing) |
| `serve-protocol.cc` + `serve-protocol-connection.cc` | `crates/nix-store/serve_protocol.blood` | 263 + 107 | `serve_protocol_tests.blood` (`SERVE_MAGIC_1/2`, `Command` codes, `BuildOptions`, `ValidPathInfo`, `DrvOutput`, `Realisation`) |
| `machines.cc` | `crates/nix-store/machines.blood` | 211 | `machines_tests.blood` (comments, `;`, schemeless `ssh://`, base64 host key, `@include`, `complete_store_reference`) |
| `indirect-root-store.cc` | `crates/nix-store/indirect_root_store.blood` | 47 | `indirect_root_store_tests.blood` (in-store guard, non-clobber check, atomic symlink swap) |
| `pathlocks.cc` + `pathlocks.hh` | `crates/nix-store-os/path_locks.blood` | 34 + 76 | `path_locks_tests.blood` (real `flock(2)` shared/exclusive/non-blocking + linear `FdLock`) |
| `local-gc.cc` | `crates/nix-store/local_gc.blood` | 152 | `local_gc_tests.blood` (linear `O(N)` `/proc` runtime GC root scanner, live Linux test) |
| `store-registration.cc` | `crates/nix-store/store_registration.blood` | 169 | `store_registration_tests.blood` (`auto` precedence, scheme dispatch, `dedup_store_refs`) |
| `schema.sql` + `ca-specific-schema.sql` | `crates/nix-store/store_db.blood` | 41 + 22 | `store_db_tests.blood` (`ValidPaths`, `Refs` `RESTRICT` + `DeleteSelfRefs`, `DerivationOutputs`, `BuildTraceV3`, GC mark-and-sweep) |
| `s3-url.cc` | `crates/nix-store/s3_url.blood` | 275 | `s3_url_tests.blood` (AWS virtual/path-style, dotted-bucket TLS fallback, custom endpoints, `versionId`) |
| `local-fs-store.cc` | `crates/nix-store/local_fs_store.blood` | 232 | `local_fs_store_tests.blood` (store-object split, `require_valid_path`, `drvs/ab/...` plain + `.bz2` log lookup) |
| `profiles.cc` | `crates/nix-store/profiles.blood` | 335 | `profiles_tests.blood` (numbered generations, idempotent create, atomic switch/rollback, retention pruning) |
| `derived-path.cc` | `crates/nix-store/derived_path.blood` | 322 | `derived_path_tests.blood` (`SingleDerivedPath`, `DerivedPath`, `^`/`!`, dynamic-derivations gate, `from_single`) |
| `named-key.cc` | `crates/nix-store/named_key.blood` | 301 | `named_key_tests.blood` (`KeyName`, real `cache.nixos.org-1` key, Ed25519 sign/verify, secret redaction, 64B mismatch) |
| `posix-fs-canonicalise.cc` | `crates/nix-util-os/posix_fs_canonicalise.blood` | 309 | `posix_fs_canonicalise_tests.blood` (post-order `0444`/`0555` `fchmod` + `MTIME_STORE=1` `futimens`/`utimens`) |
| `optimise-store.cc` | `crates/nix-store-os/optimise_store.blood` | 345 | `optimise_store_tests.blood` (NAR SHA-256 `.links/` hard-link dedup, exec-bit separation, writable skip) |
| `outputs-query.cc` | `crates/nix-store/outputs_query.blood` | 248 | `outputs_query_tests.blood` (static, CA, dynamic-derivation chain, memoization cache hits, `MissingRealisation`) |
| `remote-fs-accessor.cc` | `crates/nix-store/remote_fs_accessor.blood` | 66 | `remote_fs_accessor_tests.blood` (two-level NAR hash dedup, `maybe_lstat`/`read_directory`/`read_link`/`read_file`, validity gate) |
| `restricted-store.cc` | `crates/nix-store/restricted_store.blood` | 412 | `restricted_store_tests.blood` (allowlist, metadata censoring, `queryMissing` partition, build-mode gate, closure expansion) |
| `nar-info-disk-cache.cc` | `crates/nix-store/nar_info_disk_cache.blood` | 437 | `nar_info_disk_cache_tests.blood` (`BinaryCaches`/`NARs`/`BuildTrace`/`LastPurge`, `i64` TTL expiry, purge retention floors) |
| `local-overlay-store.cc` | `crates/nix-store/local_overlay_store.blood` | 303 | `local_overlay_store_tests.blood` (stacked `/proc/self/mounts` verify, lower closure sync, fallback queries, whiteout-free delete) |
| `http-binary-cache-store.cc` | `crates/nix-store/http_binary_cache_store.blood` | 385 | `http_binary_cache_store_tests.blood` (authority check, relative URLs, same-origin TLS certs, S3 query inherit, 60s disable backoff, topo sort) |
| `serve-protocol-connection.cc` | `crates/nix-store/serve_protocol_connection.blood` | 107 | `serve_protocol_connection_tests.blood` (server handshake, request framing, import ack, unsolicited-path guard) |
| `worker-protocol-connection.cc` | `crates/nix-store/worker_protocol_connection.blood` | 296 | `worker_protocol_connection_tests.blood` (feature intersection, `STDERR_*` activity/result/error stream decoder, request framing) |
| `misc.cc` *(subset)* | `crates/nix-store/store_closure.blood` | 427 | `store_closure_tests.blood` (`computeFSClosure` forward/reverse/outputs/derivers + `getDerivationCA`) |
| `s3-binary-cache-store.cc` | `crates/nix-store/s3_binary_cache_store.blood` | 495 | `s3_binary_cache_store_tests.blood` (5 MiB–5 GiB bounds, auto-chunked multipart plan, RFC 1864 `Content-MD5`, XML-escaped ETags) |
| `binary-cache-store.cc` | `crates/nix-store/binary_cache_store.blood` | 751 | `binary_cache_store_tests.blood` (`nix-cache-info`, NAR URLs, `.doi`/`log/`/`debuginfo/` layout, Ed25519 `.narinfo` signing) |
| `dummy-store.cc` | `crates/nix-store/dummy_store.blood` | 489 | `dummy_store_tests.blood` (in-memory flat/NAR/drv/realisation store, on-demand `.drv` info, `read_only`/guard checks) |
| `sqlite.cc` + `schema.sql` | `crates/nix-store-os/sqlite_store.blood` | 304 + 41 | `sqlite_store_tests.blood` (real on-disk Nix `schema.sql` + `BuildTraceV3` via pure-Blood `bsqlite`, zero C FFI) |
| `nar-info-disk-cache.cc` *(disk)* | `crates/nix-store-os/nar_info_disk_cache_sqlite.blood` | 437 | `nar_info_disk_cache_sqlite_tests.blood` (on-disk `binary-cache-v8.sqlite` `BinaryCaches`/`NARs`/`BuildTrace`/`LastPurge` via `bsqlite`) |
| `eval-cache.cc` *(disk)* | `crates/nix-store-os/eval_cache_sqlite.blood` | 832 | `eval_cache_sqlite_tests.blood` (on-disk `eval-cache-v6` `Attributes` via pure-Blood `bsqlite`) |

### 6.5 — `libexpr` *(zero-FFI `nix_expr` crate started)*

| Upstream File | Blood Module | C++ Lines | Tests / Verification |
|---|---|---:|---|
| `search-path.cc` | `crates/nix-expr/search_path.blood` | 50 | `search_path_tests.blood` (`NIX_PATH` prefix/suffix `/` boundary matching) |
| `symbol-table.hh` | `crates/nix-expr/symbol_table.blood` | 375 | `symbol_table_tests.blood` (intern/dedup/resolve, `NO_SYMBOL`, OOB guard) |
| `print.cc` *(literals/idents)* | `crates/nix-expr/print_literal.blood` | 687 | `print_literal_tests.blood` (escaping, `\${`, trailing `$`, keywords, elision) |
| `attr-path.cc` *(parse/format)* | `crates/nix-expr/attr_path.blood` | 156 | `attr_path_tests.blood` (dotted/quoted segments, unclosed quote guard) |
| `parser/lexer.cc` *(core tokenizer)* | `crates/nix-expr/lexer.blood` | — | `lexer_tests.blood` (keywords, ints/floats, strings, indented strings, `<spath>`, ops, comments) |
| `value.cc` + `print-ambiguous.cc` *(strict)* | `crates/nix-expr/value.blood` | — | `value_tests.blood` (`type_name`, `attr_get`, canonical `nix eval` formatting) |
| `eval.cc` + `parser/` *(strict core)* | `crates/nix-expr/eval_core.blood` | — | `eval_core_tests.blood` (`let`, `rec`, `if`, `assert`, ops, select/`or`/`?`; verified vs `nix eval`) |
| `json-to-value.cc` + `value-to-json.cc` | `crates/nix-expr/json_value.blood` | 217 + 176 | `json_value_tests.blood` (`fromJSON`/`toJSON`, `i64` range & NUL checks, `eval_core` integration) |
| `diagnose.cc` | `crates/nix-expr/diagnose.blood` | 55 | `diagnose_tests.blood` (`ignore`/`warn`/`fatal` parse, format, error) |
| `function-trace.cc` | `crates/nix-expr/function_trace.blood` | 22 | `function_trace_tests.blood` (`enter`/`exit` trace formatting & ordering) |
| `eval-profiler-settings.cc` | `crates/nix-expr/eval_profiler_settings.blood` | 48 | `eval_profiler_settings_tests.blood` (`disabled`/`flamegraph` parse, format, error) |
| `eval-settings.cc` *(pure subset)* | `crates/nix-expr/eval_settings.blood` | 136 | `eval_settings_tests.blood` (`is_pseudo_url`, `resolve_pseudo_url`, `parse_nix_path`) |
| `value-to-xml.cc` | `crates/nix-expr/value_to_xml.blood` | 293 | `value_to_xml_tests.blood` (byte-for-byte vs `nix 2.35.6` `builtins.toXML`, depth limit) |
| `eval-error.cc` | `crates/nix-expr/eval_error.blood` | 154 | `eval_error_tests.blood` (14 error classes, traces, suggestions, exit status) |
| `paths.cc` *(pure subset)* | `crates/nix-expr/paths.blood` | 117 | `paths_tests.blood` (`root_canon_path`, `store_canon_path`, lazy-path hash check) |
| `print-ambiguous.cc` | `crates/nix-expr/print_ambiguous.blood` | 114 | `print_ambiguous_tests.blood` (`<LAMBDA>`, `<PRIMOP>`, `<PRIMOP-APP>`, sorted attrs, `«repeated»`, depth guard) |
| `eval-cache.cc` | `crates/nix-expr/eval_cache.blood` | 832 | `eval_cache_tests.blood` (`eval-cache-v6` `AttrType` `0..8` tags, `set_attrs` sealing + stale `Missing` purge, context strings) |
| `eval-profiler.cc` | `crates/nix-expr/eval_profiler.blood` | 365 | `eval_profiler_tests.blood` (`FrameInfo` symbolization, folded flamegraph lines, sampling interval throttling) |
| `get-drvs.cc` | `crates/nix-expr/get_drvs.blood` | 475 | `get_drvs_tests.blood` (`PackageInfo` extraction, `check_meta`, `outputs`/`meta.outputsToInstall`, `.drv` check) |
| `value/context.cc` | `crates/nix-expr/string_context.blood` | 115 | `string_context_tests.blood` (`Opaque`/`DrvDeep`/`Built`, `dynamic-derivations` gate, sorted dedup set) |
| `nixexpr.hh` *(arena AST)* | `crates/nix-expr/ast.blood` | — | `ast_tests.blood` (`ExprId` arena, exact spans, S-expression snapshot formatter) |
| `parser/` *(single-pass AST)* | `crates/nix-expr/parser.blood` | — | `parser_tests.blood` (precedence, lambdas, `let`/`rec`/`inherit`/`with`, `${...}`, exact `line:col` spans) |
| `eval.cc` *(lazy thunk VM)* | `crates/nix-expr/thunk_eval.blood` | — | `thunk_eval_tests.blood` (lazy attrs/lists/let, mutual recursion, blackhole `InfiniteRecursion`, memoization, real lazy `tryEval`) |

### 6.6 — `libcmd` / `nix` CLI *(3 CLIs live)*
- `bloody-nix-hash` (`file`, `path`, `convert`; zero C FFI, `13/13` vs `nix 2.35.6`)
- `bloody-nix-eval` (`--expr`, `--file`, `--json`, `--version`; zero C FFI, lazy `thunk_eval` VM, `113` builtins, verified vs `nix eval` & `300/300` diff fuzz)
- `bloody-nix-store` (`ping`, `is-valid`, `path-info [--json]`, `query-valid-paths [--substitute]`, `nar-hash [--type]`, `fetch-cache`, `daemon`; live `nix-daemon` RPC v1.38 + Blood-native server + signed cache pull)

---

## BloodyOS Roadmap (Phases A–J)

Goal: **vanilla BloodyOS** — rewrite only the Nix, minimal `nixpkgs`, and NixOS pieces needed to boot and operate a blazing-fast, declarative, reproducible base OS **100% in Blood** inside this monorepo (`bloody-nix`), shipping only the minimal packages needed to boot (QEMU & WSL2), then plan expansion deliberately from a working base OS. Dev playground ready via `shell.nix` (`sqlite`, `qemu_kvm`, `gdb`, `socat`, `bzip2`, `e2fsprogs`, `squashfsTools`, `libseccomp`, `util-linux`, `strace`, `clang`, `lld`).

**Conventions:**
- Keep `nix_util`, `nix_store`, and `nix_expr` **100% zero C FFI**; isolate syscalls/SQLite/TLS in `nix_util_os`, `nix_store_os`, and `nix_builder`.
- Create new crate/OS directories (`nix-store-os/`, `nix-builder/`, `nix-fetchers/`, `bloody-init/`, `bloody-switch/`, `os/`) only when shipping real code + tests — no empty stubs.
- Keep built images (`qcow2`, WSL tarballs, bootstrap caches) out of git (`dist/`).

### Phase A — Store Engine, OS Layer & Daemon Protocol *(Complete)*
- **A.1 Pure `libstore`:** **complete** (`references.cc`, `derived-path-map.cc`, `common-protocol.cc`, `export-import.cc`, `make-content-addressed.cc`, `outputs-query.cc`, `remote-fs-accessor.cc`, `restricted-store.cc`, `nar-info-disk-cache.cc`, `local-overlay-store.cc`, `http-binary-cache-store.cc`, `s3-binary-cache-store.cc`, `binary-cache-store.cc`, `dummy-store.cc`, `store_closure.blood` subset of `misc.cc`).
- **A.2 Tier C POSIX/Linux (`crates/nix-util-os`):** **complete** (`async/stream-descriptor.cc` `47`, `linux/linux-namespaces.cc` `203`, `unix/users.cc` `70`, `linux/cgroup.cc` `189`, `unix/signals.cc` `117`, `unix/current-process.cc` `67`, `unix/file-descriptor.cc` `357`, `unix/file-system.cc` `421`, `unix/processes.cc` `441`, `linux/processes.cc` `410`). Raw `vfork`/`clone`/`unshare`/`mount`/`pivot_root`/`setns`/`SYS_setuid32`/`setrlimit` sandbox syscalls live in Phase C (`crates/nix-builder`).
- **A.3 Store DB & GC (`crates/nix-store-os`):** **complete via pure-Blood `bsqlite` (zero C FFI!)** (`sqlite_store.blood` matching exact `schema.sql` + `ca-specific-schema.sql`, `DeleteSelfRefs` trigger, parameterized CRUD; `nar_info_disk_cache_sqlite.blood` persisting `binary-cache-v8.sqlite`; `eval_cache_sqlite.blood` persisting `eval-cache-v6`), plus `store_db.blood`, `local-gc.cc`, `local-binary-cache-store.cc`, `indirect-root-store.cc`, `pathlocks.cc`, `store-registration.cc`.
- **A.4 Daemon RPC:** **complete** (`uds-remote-store.cc` live handshake v1.38 + `IsValidPath` + `QueryPathInfo` + `QueryValidPaths` + `AddTempRoot` + streaming `NarFromPath` verified vs `nix-daemon 2.35.6`; `bloody-nix-store` exposes `ping`, `is-valid`, `path-info`, `query-valid-paths`, `nar-hash`; `serve-protocol.cc`, `serve-protocol-connection.cc`, `worker-protocol.cc`, `worker-protocol-connection.cc`). **Next:** recorded wire-transcript tests + optional `nar-bridge` HTTP server (`pkg/http`).
- **Exit gate:** standalone local store (`bsqlite` + GC + cache) and live daemon RPC parity verified end-to-end.

### Phase B — Full Lazy Evaluator (`crates/nix-expr` + `bloody-nix-eval`)
- **B.1 Foundations:** **complete** (`function-trace.cc`, `diagnose.cc`, `eval-profiler.cc`, `eval-profiler-settings.cc`, `eval-settings.cc` pure, `value-to-xml.cc`, `eval-error.cc`, `paths.cc` pure, `print-ambiguous.cc`, `eval-cache.cc`, `get-drvs.cc`).
- **B.2 Syntax & interpolation:** **complete** (`${...}` interpolation, `\${`/`''$`/`'''` escapes, indented-string dedent, path literals `./`, `../`, `/abs`, `inherit`/`inherit (s)`, `with` scoping stack; verified byte-for-byte vs `nix 2.35.6`).
- **B.3 Functions & closures:** **complete** (`x: body`, `{ a, b ? default, ... } @ args: body`, `args @ { ... }: body`, curried application, lexical capture, recursive `let`/`rec` functions; verified vs `nix 2.35.6` & `builtins.toXML`).
- **B.4 Laziness, VM split & contexts *(done & live in `bloody-nix-eval`)*:** `string_context.blood` (`Opaque`/`DrvDeep`/`Built` + sorted `StringContext`), `ast.blood` (arena `ExprId` + spans), `parser.blood` (single-pass parser w/ `${...}` ASTs + exact `line:col` spans + shared `dedent_indented`), and `thunk_eval.blood` (memoized `ThunkId` heap, `BlackHole` `InfiniteRecursion`, shared `EnvId` chain, full `StringContext` propagation, multi-output `derivation` + `builtins.derivationStrict` + `__structuredAttrs`, transitive `inputMaskDerivation` / `unparse_masked` verified bit-for-bit on `toFile -> d1 -> d2` vs `nix 2.35.6`, multi-file ASTs + `import` incl. `default.nix` + caching, `readFile`, `pathExists`, `readDir`, real lazy `builtins.tryEval`, mutual recursion).
- **B.5 Builtins & CLI *(done)*:** **113 builtins** (full list in [spec/syntax.md](../spec/syntax.md); auto-checked by `scripts/sync_stats.py`) + IEEE 754 `f64` arithmetic/comparisons/`floor`/`ceil` (`300/300` diff fuzz vs `nix 2.35.6`).
- **B.6 Cross-Project Characterization & Hardening *(in progress)*:**
  - [x] Dedicated `*_tests.blood` for every module (`0` missing) and `len() -` underflow audit (`lru_cache`, `base_nix32`, `os_canon_path`).
  - [x] GitHub Actions pinned to full commit SHAs (Node 24 majors `v7`/`v6`/`v5`, 0 CI warnings).
  - [x] Automated drift & dedup gates (`scripts/sync_stats.py`, `scripts/coverage_audit.sh`, `.agents/rules/zero-drift-and-dedup.md`, pre-push hook in `.agents/hooks/safety_gate.py`).
  - [x] Fuzzing on `nar.parse_dump`, `derivations.parse`, `worker_protocol_connection.decode_stderr_stream`, and `thunk_eval`.
  - [x] `__structuredAttrs` + `builtins.derivationStrict` + multi-output + transitive `inputMaskDerivation` parity vs `nix 2.35.6`.
  - [x] IEEE 754 float parity (`-0.0`, `int`/`float` promotion, `floor`/`ceil`) vs `nix 2.35.6`.
  - [x] Curated `tests/lang/` differential matrix (`9` multi-feature suites) + `nix-instantiate --parse` round-trip checks wired into `scripts/test_suite.sh`.
  - [x] Recorded live `nix-daemon 2.35.6` handshake wire-capture fixture (`tests/store/daemon_handshake_v138.hex`) decoded on VM/native/sanitizers.
  - [x] Byte-oriented Nix strings (arbitrary non-NUL `Vec<u8>` bytes in `thunk_eval`, byte-indexed `substring`/`stringLength`/`replaceStrings`/`hashString`, `dedent_indented_bytes`, binary `readFile` + NUL rejection, strict `toJSON` UTF-8 validation, high-byte `tests/lang/lang_bytes.nix` verified vs `nix 2.35.6`).
  - [x] CLI SBOM/checksum release generator (`scripts/release_artifacts.sh` -> `SHA256SUMS` + CycloneDX 1.5 `sbom.cdx.json` in `dist/release/`) and `flake.nix` dev parity (`devShells.default` reusing `shell.nix`, `formatter`, `checks.scripts-syntax`).
  - [ ] Nightly `tests/lang/` + `--tsan` lane once multi-threaded concurrency lands.
- **Exit gate:** `bloody-nix-eval` evaluates `lib/{trivial,lists,attrsets}.nix`, `.drv` ATerm goldens, `tests/lang/` (`9` suites), and `300/300` `scripts/diff_fuzz.py` cases vs `nix 2.35.6` *(met)*.

### Phase C — Sandboxed Linux Builder (`crates/nix-builder`) *(C.1–C.3 done)*
- **C.1 Env & namespace plan:** `build_env.blood` (deterministic `HOME`/`TZ`/`SOURCE_DATE_EPOCH`/`PATH`/`TMPDIR`/`NIX_BUILD_CORES`, `__structuredAttrs` `.attrs.json`, FOD vs hermetic vs builtin classification) and `sandbox_plan.blood` (`CLONE_NEW*` bitmasks, read-only `/nix/store` binds, writable `/build`, minimal `/proc` & `/dev`, `uid_map`/`gid_map`, `pivot_root` plan, offline-vs-FOD network gate).
- **C.2 Verification & atomic promotion:** `output_scanner.blood` (reuses `nix_util.fs_nar`, `nix_store.path_references.scan_bytes`, `nix_store.content_address`, and `nix_store_os.posix_fs_canonicalise` for FOD hash checks, runtime ref scanning, `0444`/`0555` + `mtime=1`, and idempotent atomic store rename).
- **C.3 Local hermetic builder:** `local_builder.blood` (scrubbed deterministic env, staged output remapping, `.attrs.json`, log capture, ref scanning, atomic store promotion).
- **Exit gate:** Multi-step derivation (`step1 -> step2`) built twice into independent stores with bit-for-bit identical NAR hash/size and retained runtime reference *(met in `local_builder_tests.blood`)*.

### Phase D — Fetchers, Lockfiles & Binary Cache (`crates/nix-fetchers`) *(D.1–D.4 done)*
- **D.1 Lockfiles:** `lockfile.blood` (`bloody.lock` v1 reader/writer + stock Nix `flake.lock` v7 reader with SRI `narHash` validation).
- **D.2 Signed binary cache client:** `cache_fetcher.blood` (reuses `local_binary_cache_store`, `nar_info`, `named_key`, `compression.decompress_with_limit`, and `fs_sink.restore_nar_to_path` to verify Ed25519 sigs, compressed file hash/size, NAR hash/size, and unpack into an empty store).
- **D.3 `nar-bridge` HTTP/1.1 handler:** `nar_bridge.blood` (serves `/nix-cache-info`, `/<hash>.narinfo`, `/nar/<file>`, rejects non-`GET`, traversal, and malformed requests).
- **D.4 Content-addressed dedup:** `castore.blood` (fixed-chunk SHA-256 deduplicated blob store + manifest round-trip verification).
- **Exit gate:** Empty store pulls, Ed25519-verifies, decompresses, and unpacks a signed `.nar.gz` package closure with zero C++ `nix` *(met in `cache_fetcher_tests.blood`)*.

### Phase E — Declarative OS Modules & Atomic Generations (`crates/bloody-switch` + `os/`) *(Complete)*
- **E.1 Generations:** `crates/bloody-switch/generation.blood` (reuses `nix_store.profiles` for `boot`, `switch`, `rollback`, `list-generations`, and `gc` protecting active & booted generations).
- **E.2 `/etc` symlink farm:** `crates/bloody-switch/etc_builder.blood` (deterministic `hostname`, `timezone`, `hosts`, `wsl.conf`, `passwd`, `group`, `bloody/services.conf`, `bloody/firewall.conf`, atomic symlink swap, `.bloody-managed` stale-link cleanup).
- **E.3 Declarative OS modules:** `os/modules/{system,users,networking,wsl,services,default}.nix` (evaluated natively by `bloody-nix-eval --file --json`, matching `nix 2.35.6`).
- **E.4 CLI:** `crates/bloody-switch/main.blood` (`init-etc`, `switch`, `boot`, `rollback`, `list-generations`, `gc`).
- **Exit gate:** `switch v1 -> switch v2 -> verify live /etc -> rollback v1 -> verify exact revert -> gc` *(met in `generation_tests.blood`)*.

### Phase F — Minimal Bootable OS (`os/pkgs/`, `os/targets/`, `crates/bloody-init`) *(Complete)*
- **F.1 PID 1 supervisor:** `crates/bloody-init/supervisor.blood` + `main.blood` (early-boot mount plan reusing `linux_namespaces`, service TSV parser, `always`/`on-failure`/`never` restart policy reusing `cgroup_os.backoff_delay_ms`, `--plan`/`--check`/`--run`).
- **F.2 Package manifest & targets:** `os/pkgs/default.nix` (`19` minimal BloodyOS packages), `os/targets/qemu-x86_64/config.nix` (`qcow2`), and `os/targets/wsl-x86_64/config.nix` (`tar.gz`), all evaluated natively by `bloody-nix-eval` vs `nix 2.35.6`.
- **F.3 Deterministic rootfs & image assembler:** `scripts/build_rootfs.sh` builds all 6 Blood binaries (`bloody-nix-{hash,eval,store}`, `bloody-switch`, `bloody-init`, `bloody-coreutils`) with `--release --lto thin` (or copies them via `--prebuilt-dir`), self-builds generation 1 `/etc` (`12` declarative files incl. `services.tsv`, `fstab`, `nsswitch.conf`, `profile` with `SSL_CERT_FILE`, and `generateResolvConf = true`) via `bloody-switch rebuild` into `.bloody-units/` hard-linked store paths, bundles static `busybox` `/bin/sh`, readable `mount`, GNU `coreutils`, `grep`/`sed`/`awk`/`find`/`xargs`/`tar`/`gzip`, `curl`, `ip`, TLS CA bundle, glibc NSS DNS modules, and ELF runtime libraries, sets `/tmp` to `1777`, rewrites staging symlinks to rootfs-relative targets, validates `services.tsv` via `bloody-init --check`, and outputs deterministic `bloodyos-wsl-x86_64.tar.gz` / `bloodyos-qemu-x86_64.tar.gz` + `qemu.args` (+ `bloodyos-initramfs.cpio.gz` when `cpio` is installed) with verified `SHA256SUMS`.

### Phase G — Self-Hosting & Hardening *(complete)*
- [x] `tests/os/run.sh` (double-build `wsl-x86_64` SHA-256 determinism, symlink/mode audit, extracted `bloody-nix-eval` vs `nix 2.35.6`, rapid `switch`/`rollback`/`boot`/`gc` chaos cycle, negative/escape + live `--ctl-serve` reload checks, isolated `unshare -rU chroot` self-containment test).
- [x] Windows-host `wsl --import BloodyOS` live boot verified (`busybox ash` as default user `bloody`, HTTPS `curl`, `ip`, self-built gen 1, mutation `rebuild -> rollback`).
- [x] External Linux `6.18.68` `bzImage` QEMU boot smoke test verified (`-cpu max`, `rdinit=/sbin/bloody-stage1`, `control-plane: with exit code 0 -> ServiceState.Stopped`, `BloodyOS init ready (PID 1)`, live `# ` serial shell in `2.97s`).
- [x] Blood `0.0.26` (`--lto thin`) CLI, build, and `bloody-switch rebuild` benchmarks updated vs `nix 2.35.6` in [docs/benchmarks.md](benchmarks.md) (`eval` `0.57` vs `16.93 ms`, `hash path` `0.52` vs `16.05 ms`, `rebuild` cold `9.23 ms` / no-op `--native` `0.56 ms` vs `34.45 ms` baseline).
- [x] Self-hosting verified via `scripts/bootstrap_check.sh` (all 6 binaries rebuilt inside isolated BloodyOS chroot on Blood `0.0.26` `--lto thin` with **identical SHA-256 checksums** vs Stage 1 on both NixOS and Ubuntu 24.04 CI).

### Phase H — Working BloodyOS Userland & Control Plane *(Complete)*
- [x] **H.1 Essential userland packages:** bundled `xz`, `zstd`, `bzip2`, `diff`, `cmp`, `patch`, `less`, `which`, `ps`, `free`, `jq`, `nano`, `ssh`, and `openssl` into `scripts/build_rootfs.sh` (`20M` reproducible tarball; verified in isolated `unshare -rU chroot` + QEMU Linux `6.18.68`).
- [x] **H.2 Signed binary-cache CLI:** wired `bloody-nix-store fetch-cache` reusing zero-FFI `nix_fetchers.cache_fetcher` + `nix_store.named_key`.
- [x] **H.3 Blood-native `nix-daemon` server loop:** `crates/nix-store-os/daemon_server.blood` + `bloody-nix-store daemon` serve `worker_protocol 1.38` (`SetOptions`, `IsValidPath`, `QueryReferrers`, `AddTempRoot`, `QueryDeriver`, `QueryAllValidPaths`, `QueryPathInfo`, `QueryPathFromHashPart`, `QueryValidPaths`, `QuerySubstitutablePaths`, `QueryValidDerivers`, `NarFromPath`, `QueryMissing`) over Unix sockets backed by `sqlite_store` + `nix_util.fs_nar`. Verified live against **both** `bloody-nix-store ping` and **upstream C++ `nix 2.35.6 store info --store unix://...`** (`Version: bloody-nix-0.4.0`, `Trusted: 1`).
- [x] **H.4 Adversarial hardening & Blood-native `bloody-coreutils`:** fixed unbounded collection-count OOM DoS (`MAX_DAEMON_COLLECTION_LEN = 65536`), SQL `LIKE` wildcard injection in `query_path_from_hash_part`, `DerivationOutputs` lookup in `query_valid_derivers`, `bloody-init` `max_restarts > u32::MAX` & NUL validation, and added zero-C-FFI `crates/bloody-coreutils` (29 everyday commands verified in unit tests + chroot + **self-hosting check: all 6 binaries identical**). Remaining non-Blood components inside BloodyOS are explicitly scoped to the Linux kernel, `glibc`, `busybox` `ash`, `mount`, `bloody-stage1`, and external C networking/compression/editor tools (`curl`, `openssl`, `ssh`, `ip`, `nano`, etc.).

### Phase I — Native Blood Config & Fast Incremental Switching *(Complete)*
Make BloodyOS rebuilds and switches near-instant by leaning into Blood's fast incremental compiler and sub-millisecond runtime instead of re-evaluating and rewriting everything from scratch:
- [x] **I.1 Native Blood config schema (`crates/bloody-switch/native_config.blood`):** typed, compile-checked `wsl-x86_64` / `qemu-x86_64` defaults + validation + `bloody-switch rebuild --native <target>`, verified bit-for-bit against evaluated `os/targets/*/config.nix`.
- [x] **I.2 Content-addressed per-unit caching:** `write_system_etc_cached` hashes each rendered `/etc` unit (`SHA-256(rel\0content)`) into `<store>/.bloody-units/<digest>` and hard-links unchanged files via `std.sys.Fs.link_os` (`written=3, reused=8` on 1-field hostname edit).
- [x] **I.3 Incremental `bloody-switch rebuild`:** no-op fast path skips all writes/symlinks when `current_system_link` matches `out_dir`; `activate_etc_incremental` skips unchanged symlinks and skips rewriting `.bloody-managed` when clean; `bloody-switch diff <sys-a> <sys-b>` and automatic `reload=<services>` classification (`sshd`, `init`, `firewall`, `network`, `wsl`, `users`, `timezone`), plus `--json` and `--hostname`/`--timezone` overrides.
- [x] **I.4 Build & switch benchmarks:** recorded Blood `0.0.26` (`--lto thin`) vs `nix 2.35.6` CLI & rebuild timings (cold `9.23 ms` `3.7×` faster, 1-field edit `5.96 ms` `5.8×` faster, no-op `.nix` `0.88 ms` `39.2×` faster, no-op `--native` `0.56 ms` `61.6×` faster) in [docs/benchmarks.md](benchmarks.md).
- [x] **I.5 Fast rootfs & CI builds:** benchmarked sequential (`7.8s`) vs shell-parallel (`45.3s` lock/ThinLTO contention — kept sequential since Blood uses `BLOOD_JOBS` internally), added `--prebuilt-dir` to `scripts/build_rootfs.sh` for dual `wsl`/`qemu` packaging without recompiling, pinned `--lto thin` across Stage 1/2 (all 6 binaries identical on NixOS & Ubuntu 24.04), and cached `~/.blood` + `~/.cache/blood/v1/pkgs` via `.github/actions/setup-blood`.

### Phase J — Vanilla Base OS (Ultra-Granular Execution Plan)
Goal: complete only the minimal components required for a self-contained, blazing-fast, declarative, reproducible Blood-native base OS — every sub-item ships unit + local/CI integration tests and Nix (C++) vs Blood benchmarks in [docs/benchmarks.md](benchmarks.md).

- [x] **J.1 Live `bloody-switch rebuild --reload <sock>` IPC** *(zero subprocesses via `std.sys.Unix`)*:
  - **Files:** `crates/bloody-switch/{etc_builder,main,etc_builder_tests}.blood`, `tests/os/run.sh` (connects directly to `bloody-init --ctl-serve`).
  - **Behavior:** skips socket when `reload == none` (no-op fast path preserved); otherwise sends `RELOAD <targets>\n` and verifies `OK` reply (fails non-zero on dead socket / `ERR`).
  - **Tests & CI:** unit test for `format_reload_wire` + live `bloody-switch rebuild --reload` ↔ `bloody-init --ctl-serve` integration test inside `tests/os/run.sh` (runs in `os-e2e` CI).
  - **Benchmark:** live rebuild + control-socket reload latency recorded in `docs/benchmarks.md`.
- [x] **J.2 Writable Blood-native `nix-daemon` RPC ops (`worker_protocol 1.38`)**:
  - **J.2a `Op.AddTextToStore` (`8`) & `Op.AddToStoreNar` (`39`) *(done)*:** writes validated files and framed NAR streams (`proto >= 1.23`, `FramedSource` drained on error, SHA-256 + size verified before disk/DB, atomic sibling staging, untrusted `ultimate`/`repair` guards, trusted `repair` rollback) into store + registers rows in `sqlite_store`.
  - **J.2b `Op.VerifyStore` (`35`) & `Op.OptimiseStore` (`34`) *(done)*:** verifies `ValidPaths` existence/NAR hash + reuses `nix_store_os.optimise_store` (clean, tampered, missing, and hard-link dedup Unix-pair tested).
  - **J.2c `Op.CollectGarbage` (`20`) & `Op.FindRoots` (`14`) *(done)*:** combines temp roots, `<store_dir>/gcroots`, and `local_gc.find_runtime_roots`; deletes referrers-before-references via `store_db` reachability + `posix_fs_canonicalise.make_writable_tree` + `delete_path` with trailing `obsolete: u64` wire parity (`daemon.cc:831`) and path/liveness safety guards.
  - **J.2d `Op.BuildDerivation` (`36`) *(done)*:** broke the `nix_store_os` ↔ `nix_builder` cycle by moving `posix_fs_canonicalise` into `nix_util_os`, added `derivations.parse_output_fields` + `common_protocol.write_build_result`, and wired `sandbox_runner.build_derivation_sandboxed` (`unshare` + `pivot_root`) into `daemon_server.blood` (trusted build + DB register, untrusted non-CA rejection, failing builder `PermanentFailure`).
  - **Tests & CI:** 11 Unix-pair tests in `daemon_server_tests.blood` + live C++ `nix 2.35.6` interop in `tests/integration/run.sh` (`verify` CI).
  - **Benchmark:** `std.MmapTable` (`nix_store_os.mmap_index`) `35.3×` faster than linear scan; `nix store add` / `verify` RPC benchmarked alongside CLI/switch timings in `docs/benchmarks.md`.
- [x] **J.3 Stdin pipelines & POSIX flags in `bloody-coreutils`** *(zero C FFI)*:
  - **J.3a Stdin streaming (`-` or omitted file):** `cat`, `grep`, `head`, `tail`, `wc`, `sort`, `uniq`, `cut`.
  - **J.3b Core filesystem flags:** `cp -r`, `ls -l` / `-a`, `mkdir -p`, `rm -rf`, `chmod` (fd-based `fchmod` via `std.sys.set_file_mode`).
  - **J.3c Missing pipeline helpers:** `tee` (`-a`), `tr` (`-d`), `env` (`-i`, `KEY=VAL cmd`), `which` (`stat_follow_os`).
  - **Tests & CI:** 8 pure/FS unit tests in `ops_tests.blood` + 6-stage pipe smoke test + `os-e2e` CI.
  - **Benchmark:** Blood `bloody-coreutils` vs GNU `coreutils` startup + small-file throughput.
- [x] **J.4 Real kernel sandbox execution in `crates/nix-builder`**:
  - **Files:** `crates/nix-builder/sandbox_runner{,_tests}.blood` executing `sandbox_plan.blood` (`unshare -r -U -m -u -i -p -f [-n]`, read-only `/nix/store` bind, writable `/build` + `/outputs`, minimal `/dev` + `/proc`, `pivot_root` + `umount -l /.old-root`, fails closed with `SandboxError.Unavailable`).
  - **Tests & CI:** `strace`-verified `unshare` + `pivot_root = 0`, double-build bit-for-bit NAR hash equality (`d1 -> d2`), and negative host sentinel + read-only `/nix/store` isolation tests.
  - **Benchmark:** hermetic derivation build time vs `nix build` (C++).

### Parallel Waves K–O (Nix-in-Blood + BloodyOS)

Incremental Nix language/store porting proceeds in lockstep with BloodyOS capabilities, adopting pure-Blood `std`/`pkg/` modules where measured faster or simpler while keeping crypto/TLS frozen:

| Wave | Nix-in-Blood Track | BloodyOS Track | Status |
|---|---|---|---|
| **Wave K** | Shared `nix_util.regex_util` (`pkg/regex`), `builtins.match` & `builtins.split` (`80` builtins) | `bloody-coreutils` `grep -E`/`-i`/`-v`/`-n`, `std.MmapTable` (`nix_store_os.mmap_index`) `1,024`-key benchmark | Complete |
| **Wave L** | `pkg/tar` writer (`nix_util.tar_writer`), `pkg/zip` (`nix_util.zipfile`), `pkg/git` (`nix_fetchers.git_fetcher`) | Unified `archive_fetcher` (`.tar*`/`.zip`, `strip_root`, pre-write `narHash`) + `bloody-nix-store fetch-archive` / `fetch-git` | Complete |

### Focused Finish Plan (M1–M3 · No `nixpkgs`) *(Complete)*

Explicitly scoped to **complete Nix language parity** + **working Blood-only base OS** (no `nixpkgs` migration).

- [x] **M1 — Nix Language Core (`110 / 116` builtins, `94.8%`):**
  - Wired `nix_expr.search_path` for `<name>` (`NIX_PATH`) resolution in `thunk_eval`.
  - Added `fromTOML` (`pkg/toml`), `readFileType`, `findFile`, `path`, `filterSource`, `hashFile`, `parseDrvName`/`compareVersions` (reusing `nix_store.names`), `splitVersion`, `seq`, `deepSeq`, `genericClosure`, `groupBy`, `partition`, `zipAttrsWith`, `functionArgs`, `intersectAttrs`, `removeAttrs`, `parseFlakeRef`, and `flakeRefToString` (via `nix_util.flake_ref`).
  - Added context/pos builtins: `hasContext`, `getContext`, `appendContext`, `unsafeDiscardStringContext`, `unsafeDiscardOutputDependency`, `addDrvOutputDependencies`, `unsafeGetAttrPos`, `getEnv`, `storePath`.
  - Exit gate: `tests/lang/` (`9` suites), `109` CLI integration checks, `18` adversarial checks, `300/300` `scripts/diff_fuzz.py` cases vs `nix 2.35.6`.
- [x] **M2 — Eval → Build OS Loop:**
  - Wired `bloody-nix-store build <file.nix>` (eval → `.drv` → `Op.BuildDerivation` (`36`) in `unshare`+`pivot_root` sandbox → `sqlite_store` → `bloody-switch`) and `bloody-nix-store shell` (`--command` / interactive).
  - Wired `bloody-nix-store fetch-archive` and `fetch-git` permanently into `tests/integration/run.sh` + adversarial security tests.
- [x] **M3 — Pure-Blood Rootfs Shrink (`52` coreutils applets):**
  - Added `tar`, `gzip`/`zstd`/`xz` (`un*`/`*cat`), `diff`, `cmp`, `find`, `sed`, `xargs`, `rmdir -p`, `realpath`, `yes`, `chmod` symbolic/`-R`, `wc -w`, `sort -n`, `uniq -d/-u`, and streaming stdin `head -n N` to `bloody-coreutils` (single source of truth: `applets()` / `--list-applets`).
  - Verified all `52` applets with `104` GNU differential checks in `tests/coreutils/run.sh` (strict POSIX `sh`).
  - Pruned already-swapped tools from `scripts/build_rootfs.sh` fallback loop.
  - Replaced BloodyOS runtime `.nix` evaluation with `config.blood` + `bloody.lock` (`0` runtime `*.nix`; `tests/{eval,lang,parse}/*.nix` remain as regression fixtures).

### Live Task Tracker (Open & Closed)

Single source of truth for active and recently closed work (updated in the same PR that closes or opens each task).

#### Closed
- [x] **PR #21:** Consolidated post-M3 upgrade to Blood toolchain pin in `.github/workflows/ci.yml`, `52` coreutils applets, `bloody-nix-store shell`, `scripts/install.sh`, self-hosting check (all 6 binaries identical), closed issues `#17` and `#18`.
- [x] **PR #22:** Synced harness docs, added `act` + `actionlint` to `shell.nix`, pruned `build_rootfs.sh` fallback loop, recorded fresh benchmarks in [docs/benchmarks.md](benchmarks.md).
- [x] **PR #23:** Completed `104` coreutils GNU diff checks, fixed `cmp -l` offset padding, expanded adversarial (`18` checks) and `diff_fuzz.py` (`300/300`).
- [x] **PR #24:** Streaming `head -n N` stdin, moved `nix_util.flake_ref`, added `builtins.parseFlakeRef` / `flakeRefToString` (`110/116` builtins), profiled `bloody-nix-store` binary size.
- [x] **PR #25:** Centralized all versions in `crates/nix-util/version.blood`, enforced `.github/workflows/ci.yml` pin in `sync_stats.py`, de-versioned prose docs and skills.
- [x] **PR #26 (`refactor/ssot-applets-and-bins`):** Single-source `applets()` / `--list-applets`, enforced identical 6-binary lists across `release_artifacts.sh` and `install.sh`, codified SSoT/portability rules in `.agents/`.
- [x] **PR #27 (`perf/ci-build-once-and-cache`):** Build-once `build-bins` artifact reused by `verify`, `os-e2e` (`7m25s → 2m25s`), and `qemu-boot` (initramfs `160s → 7s`); added `~/.cache/blood/objs` cache (restore on PRs, save on `main`); split `vm-tests` out of `verify`; path-scoped heavy jobs on PRs; parallelized `coreutils` + `diff_fuzz` inside `test_suite.sh`.
- [x] **PR #28 (`perf/thunk-eval-primop-enum`):** Replaced linear primop string dispatch in `crates/nix-expr/thunk_eval.blood` with O(1) `PrimOpId` enum jump table (SSoT for name + arity), deduplicated 9 root aliases, updated `sync_stats.py` (`foldl'`+`isInt` `-28.4%`, `foldl'`+`+` `-6.5%`, `0` lint findings).
- [x] **PR #30 (`feat/offline-fetch-builtins`):** Added offline `builtins.fetchurl`, `fetchTarball`, and `fetchTree` (`110 → 113 / 116` builtins, `97.4%`, zero new deps, zero crypto/TLS changes); first warm-cache CI run (`verify` `7m11s → 1m49s`, `qemu-boot` `2m45s → 47s`).
- [x] **PR #31 (`chore/release-0.5.0-prep`):** Bumped `BLOODY_NIX_VERSION` to `0.5.0` (single source of truth in `crates/nix-util/version.blood`), removed hardcoded `0.4.0` assertions in `daemon_server_tests.blood` and `tests/integration/run.sh`, recorded warm-cache CI + `PrimOpId` benchmarks in [docs/benchmarks.md](benchmarks.md).
- [x] **Release `v0.5.0`:** Published via `.github/workflows/release.yml` (run `53260747970`, `14` assets: 6 standalone CLIs, WSL2/QEMU rootfs + initramfs, `SHA256SUMS`, CycloneDX 1.5 SBOM).
- [x] **PR #35 (`feat/wsl-x86_64-dev`):** Added optional `wsl-x86_64-dev` target (`os/targets/wsl-x86_64-dev/config.blood`, `scripts/build_rootfs.sh`, `tests/os/run.sh --target wsl-x86_64-dev`) keeping base `wsl-x86_64` at `24M`. Bundles all 7 measured `glibc` FHS links (`/lib64/ld-linux-x86-64.so.2` + 6 `/lib/*.so`), `bash`, `git` (`libexec/git-core`), `node`, real `python3` (+ `libpython` + stdlib), `/usr/bin/env`, `/mnt/c`; reproducible (`156M`) and verified inside isolated chroot.
- [x] **PR #36 (`feat/coreutils-patch-and-ci-tweak`):** Added pure-Blood `patch` applet via already-locked `pkg/diff` (`52 → 53` applets, `6` non-crypto host tools left), verified `105/105` checks under both default `sh` and `busybox 1.37.0 ash`, and gated the self-hosting check to `main`/nightly/`workflow_dispatch` (PR wall-clock dropped to **`2m57s`**, `os-e2e` **`31s`**, `build-bins` **`50s`**).
- [x] **PR #37 (`perf/gc-kahn-toposort`):** Replaced `O(N²)` GC deletion ordering in `crates/nix-store-os/daemon_server.blood` (`order_dead_for_delete`) with `O(N log N + E)` Kahn's algorithm (`1` `query_referrers` call per dead path, deterministic cycle fallback).
- [x] **PR #39 (`docs,ci`):** Rewrote `README.md` into a human-first landing page, aligned GitHub About, and renamed CI job display labels plainly.
- [x] **PR #40 (`chore/de-jargon-and-align`):** Completed Round 2 de-jargon cleanup and fixed remaining count/version drift across `AGENTS.md`, `docs/`, `tests/README.md`, and `.agents/skills/`.
- [x] **PR #41 (`feat/structured-init-logging`):** Wired zero-FFI `std.Log` + `pkg/log` into `bloody-init` and `bloody-switch` (`BLOODY_LOG`, `BLOODY_LOG_FORMAT`, default `warn`; `10/10` CI green, `BloodyOS E2E` `27s`).
- [x] **PR #42 (`perf/std-map-and-bitset`):** Swapped `thunk_eval.blood` `thunk_pos` to `std.Map<u32, _>` (`23.6×` faster) and `daemon_server.blood` `order_dead_for_delete` `emitted` to `std.BitSet` (`1.4×` faster, `8×` denser; `10/10` CI green, `BloodyOS E2E` `25s`).
- [x] **PR #43 (`feat/coreutils-free-ps-jq`):** Added pure-Blood `free`, `ps`, and `jq` applets (`53 → 56` applets, `108/108` checks; pruned from `scripts/build_rootfs.sh`; `10/10` CI green).
- [x] **PR #44 (`feat/coreutils-awk`):** Added pure-Blood `awk` applet with division-vs-regex, left-assoc/compact arithmetic, and POSIX `BEGIN`-only stdin handling (`56 → 57` applets, `109/109` checks; pruned from `scripts/build_rootfs.sh`; `10/10` CI green).
- [x] **PR #45 (`feat/coreutils-bzip2-less`):** Added pure-Blood `bzip2`/`bunzip2`/`bzcat` (also wired into `nix_util.compression`) and `less`, added `--help`/`-h` to compression applets, pruned from `scripts/build_rootfs.sh` (`57 → 61` applets, `111/111` checks; `10/10` CI green).
- [x] **PR #46 (`refactor/extract-daemon-gc`):** Extracted `daemon_gc.blood` out of `daemon_server.blood` (`2,154 → 1,930` lines; `10/10` CI green).
- [x] **PR #47 (`refactor/extract-thunk-helpers`):** Extracted `PrimOpId`, path/`NIX_PATH`, and `fmt_nix_f64` helpers into `thunk_helpers.blood` (`3,963 → 3,500` lines; `10/10` CI green).
- [x] **PR #48 (`docs/roadmap-upstream-blood-intel`):** Folded verified `anomalyco/blood` (`dev`) findings and watchlist table into `docs/roadmap.md` (`sync_stats.py --check` green).
- [x] **PR #49 (`fix/audit-low-items`):** Tightened `bzip2.blood` `max_out` overflow guard and replaced 6 `bloody-switch` test catch-alls with `?` (`10/10` CI green).
- [x] **PR #50 (`chore/release-0.6.0-prep`):** Bumped `BLOODY_NIX_VERSION` to `0.6.0`, added single-pass `compile_awk()`, documented unaudited crypto inventory in `SECURITY.md`, replaced `compgen -G` with `shopt -s nullglob` + Stage 2 `TMPDIR=/tmp` (`6/6` self-hosting identical), and added `nether-ward.yml` (`12/12` checks green).
- [x] **Release `v0.6.0`:** Published via `.github/workflows/release.yml` (run `53348900082`, `14` assets: 6 standalone CLIs, WSL2/QEMU rootfs + initramfs, `SHA256SUMS`, CycloneDX 1.5 SBOM).

#### Open Queue (in order)
- [ ] **Live Windows check — Antigravity-on-BloodyOS:** Base `BloodyOS` `v0.6.0` (`$HOME\Downloads` import) and `BloodyOS-Dev` WSL2 boot, `whoami`, HTTPS `HTTP/2 200`, `rebuild` gen 1 → 2 (`bloodyos-v2`), and `rollback` → gen 1 verified live on Windows; remaining check: re-import rebuilt `v0.6.0` `BloodyOS-Dev` (`154 MB`, `61` applets) and connect Antigravity IDE directly. Upstream Blood gap tracked at `anomalyco/blood#3224` (`std.sys.Process` lacks streaming `stdin`/`stdout`/`stderr` pipes for `bloody-coreutils env` pipelines; see also `#9956`).
- [x] **Structured init logging (`std.Log` + `pkg/log`, zero FFI):** Wired `log.Stderr` + `log.Filter.By` into `bloody-init` (incl. `supervisor.run_service_once` + `log.Ring` test) and `bloody-switch` via `BLOODY_LOG` (default `warn`) and `BLOODY_LOG_FORMAT=text|pretty|json|auto` (`pkg/time` skipped for base rootfs since `/usr/share/zoneinfo` is intentionally unbundled).
- [x] **Benchmark & adopt `std.BitSet` + `std.Map<u32, _>` (zero new deps):** `n = 4,096` × `100` rounds measured `std.BitSet` `1.4×` faster / `8×` denser than `Vec<bool>` (adopted in `daemon_server.blood` `order_dead_for_delete`), `std.IdSet` `1.1×` slower (skipped), and `std.Map<u32, _>` `23.6×` faster than `std.BTreeMap<u32, _>` (adopted for `thunk_eval.blood` `thunk_pos`).
- [x] **Optional `pkg/*` reuse review (pure, non-frozen):** Audited against actual code and skipped all three to keep deps lean:
  - *Skipped `pkg/cache`:* `crates/nix-util/lru_cache.blood` is 90 lines with zero external callers (only `lru_cache_tests.blood`, exact port of upstream `lru-cache.cc`).
  - *Skipped `pkg/graph`:* `crates/nix-store/store_closure.blood` is a 156-line lazy BFS over `StoreDb`; pre-materializing `graph.DiGraph` would scan unreachable entries.
  - *Skipped `pkg/config`:* BloodyOS uses typed `config.blood` + `bloody.lock` and Nix uses `configuration.blood`; no `.env`/TOML daemon config consumer exists.
  - *(Earlier skipped: `pkg/semver` — Nix `compareVersions` rules differ; `pkg/xml` — `toXML` already byte-exact; `pkg/binfmt` — mostly Mach-O/DWARF; `pkg/sql` — already on `bsqlite`.)*
- [x] **File-split follow-up:** Extracted `crates/nix-store-os/daemon_gc.blood` from `daemon_server.blood` and `crates/nix-expr/thunk_helpers.blood` from `thunk_eval.blood` (`3,963 → 3,500` lines; zero behavior changes).

#### Post-`v0.6.0` Backlog
- [ ] **Next Blood toolchain upgrade (`anomalyco/blood` `dev`, 1,361+ commits ahead of pin):** Expected wins include Nix-shell `clang-NN` precedence fix (`#6743`), scheduler/channel ordering fixes (`#15664`–`#15667`), compiler/bench proof reuse (`#15684`, `#15685`, `#15699`, `#15704`), and speed-build loop bounds-check versioning (`#15715`); re-test `--engine native --dev` (`#59`/`#82`) before lifting the `ld.bfd` ban.
- [ ] **Crypto/TLS backend evaluation (`crypto.awslc` + `tls.awslc` + `pkg/s3`/`s3.sigv4`):** Upstream replaced OpenSSL backends with pinned AWS-LC (`#12067`, `#15147`) and still marks pure-Blood `std.crypto` / `*.Unaudited` unaudited (`#10317`); evaluate `allow_ffi: true` AWS-LC opt-in only with explicit user approval (thin bindings remain unaudited; track `#13029` mutex scaling, `#13859` musl, and `#8025` wider HTTP TLS seam) to drop `curl`/`openssl` from BloodyOS and unlock HTTPS binary caches & S3.
- [ ] **Extract `bloody-coreutils` (compare with upstream `blood-tools`):** Once Blood stabilizes past `v0.0.x` churn, decide what to extract vs deduplicate against upstream's standalone CLI apps (`bawk2`, `bjq`, `bdiff`, `bsed`, `bsort`, `bhash`, `bwc`); note upstream has no in-process `bzip2` (`#2810` closed not planned), so `nix_util.bzip2` remains our own.
- [x] Replace remaining `2` non-crypto host tools in BloodyOS rootfs (`bzip2`, `less`) — pure-Blood `bzip2`/`bunzip2`/`bzcat` (also wired into `nix_util.compression`) and `less` (`57 → 61` applets; only `nano` + boundary tools remain).
- [ ] **Nightly `--tsan` lane:** Keep gated on multi-threaded concurrency plus upstream fixes for `#9134` (false `Channel` data race between `Thread.spawn` and tasks) and `#13516` (`ld.lld` 18 `--icf=safe` SIGSEGV with `--ubsan`/`--tsan`).
- [ ] **Upstream Blood safety guardrails (ongoing):** Avoid `std.sys.Fs.Lock` (`#15676` unlinks lock path on release; `bloody-nix` has `0` usages and uses `nix_store_os.path_locks`), and use `std.SecureMap` (not `std.Map`) for any future hash map keyed on untrusted strings/inputs (per `.github/SECURITY.md`).

#### Upstream Blood Watchlist (`anomalyco/blood`, checked `2027-01-02`)
| Issue / PR | Status | Relevance to `bloody-nix` / BloodyOS |
|---|---|---|
| `#10317` | Open | Independent `std.crypto` audit & production-readiness roadmap |
| `#12067` / `#15147` | Merged | Replaced `*.openssl` with `crypto.awslc` / `tls.awslc` (`allow_ffi: true`, thin bindings unaudited) |
| `#13029` / `#13859` / `#8025` | Open | `tls.awslc` mutex scaling, musl target support, and wider `pkg/http` TLS seam |
| `#3224` / `#9956` | Open | `std.sys.Process` streaming child stdio pipes (`bloody-coreutils env`) & `IoChild` unread output |
| `#15676` | Open | `std.sys.Fs.Lock.release` unlinks lock path (avoid; we use `path_locks`) |
| `#9134` / `#13516` | Open | `--tsan` false `Channel` race & `ld.lld` 18 `--icf=safe` SIGSEGV |
| `#6743` / `#59` / `#82` | Closed | Nix-shell `clang-NN` selection fix & historical `ld.bfd` `--dev` TLS mismatch fixes |
| `#15715` | Open | Speed-only BIR loop bounds-check versioning (`-54%` cycles on `Vec<f64>` matmul) |
| `#15677` / `#15700` | Open | `blood test` repeated link-plan cost (`std.Tape` + `Fs`) & checked-int loop cost report |
| `#2810` | Closed | No upstream `bzip2` package yet; `crates/nix-util/bzip2.blood` fills the gap |

### Explicit System Boundary (Out of Scope)
Linux x86_64 only (no `macOS`/`BSD`/`Windows`), Linux kernel, `glibc`, `clang`/`lld`, TLS/crypto (`curl`/`openssl`/`ssh`, frozen until Blood marks `pkg/tls`/`std.crypto` audited), `busybox ash`, `ip`/`dhcpcd`, and `nixpkgs`.

### Deferred
- Non-Linux platform backends (`darwin/` `140`, `freebsd/` `125`, `windows/` `1,805`).
- Full `nixpkgs` (`100k+` packages) and non-core `libexpr/primops.cc` (`5,412` lines) tail.
