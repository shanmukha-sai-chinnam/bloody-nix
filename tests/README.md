# `bloody-nix` Verification & Evaluation Suite

Full multi-layer testing strategy covering unit invariants, language evals, CLI integration, differential parity against `nix 2.35.6`, fuzzing, sanitizers, and performance checks:

| Layer | Location | Runner | Current Coverage |
|---|---|---|---|
| Unit & invariant tests | `crates/*/*_tests.blood` | `blood test --release` | 440 / 440 across all 7 library crates (incl. `misc_unit_tests`, `invariants_tests`, `i64::MIN / -1`, shadowing, `derivation`, `worker_protocol`, `worker_protocol_connection` + live `daemon_handshake_v138.hex`, `serve_protocol`, `serve_protocol_connection`, `machines`, `indirect_root_store`, `path_locks`, `local_gc`, `store_registration`, `store_db`, `store_closure`, `s3_url`, `s3_binary_cache_store`, `binary_cache_store`, `dummy_store`, `local_fs_store`, `profiles`, `derived_path`, `named_key`, `posix_fs_canonicalise`, `optimise_store`, `sqlite_store`, `nar_info_disk_cache_sqlite`, `eval_cache_sqlite`, `outputs_query`, `remote_fs_accessor`, `restricted_store`, `nar_info_disk_cache`, `local_overlay_store`, `http_binary_cache_store`, `linux_namespaces`, `users`, `cgroup_os`, `print_ambiguous`, `eval_cache`, `eval_profiler`, `get_drvs`, `string_context`, `ast`, `parser`, `thunk_eval`, `local_binary_cache_store`, `stream_descriptor`, live `uds_remote_store`) |
| Golden & language matrix | `tests/eval/*.{nix,out,json}`, `tests/lang/*.nix`, `tests/store/*.{drv,expected-path,hex}` | `scripts/test_suite.sh` | 19 multi-feature `.nix` programs (precedence, scoping, escapes, assoc, `rec`, `//`, `++`, `or`, `?`, `inherit`, `with`, dedent, `${...}`, lambdas/closures, `106` builtins, multi-output `derivation`, `derivationStrict`, transitive `inputMaskDerivation`, `__structuredAttrs`, `toFile`, `replaceStrings`, `placeholder`, `sort`, `groupBy`, `partition`, `mapAttrs`, `functionArgs`), `9` `tests/lang/` differential suites (`nix-instantiate --parse` + `nix eval`), and live `daemon_handshake_v138.hex` wire capture |
| Negative / exact-span tests | `tests/parse/err_*.{nix,err}`, `tests/eval/err_*.{nix,err}` | `scripts/test_suite.sh` | 18 error fixtures (10 eval + 8 parse span incl. `4:3`, `2:1`, `2:7`, `1:1`, `1:3`, `1:8`; overflow, div0, type errors, syntax errors) |
| End-to-end CLI integration | `tests/integration/run.sh` | `scripts/test_suite.sh` | 105 checks (`bloody-nix-hash` 5 algos × 6 chunk sizes + binary + complex NAR tree + `convert` matrix + adversarial flags; `bloody-nix-eval` flag order, depth limit, adversarial args, `lib/*.nix` `--file`; `bloody-nix-store` live `ping`, `is-valid`, `path-info --json`, `query-valid-paths`, `nar-hash` vs `nix 2.35.6`) |
| Differential grammar fuzzer | `scripts/diff_fuzz.py` | `scripts/test_suite.sh` | 80 seeded random valid Nix exprs verified byte-for-byte vs `nix eval` & `nix eval --json` |
| Deterministic parser/eval fuzz | `crates/*/fuzz_tests.blood` | `scripts/test_suite.sh --fuzz` / CI | 8 VM/native fuzz tests (lexer mutations, `eval_core` + `thunk_eval` random grammar fragments, `MAX_DEPTH`, `.drv` truncations, `decode_stderr_stream`, `nar.parse_dump`) |
| BloodyOS E2E & chroot | `tests/os/run.sh` | `tests/os/run.sh` | Double-build SHA-256 determinism, symlink/mode hygiene, `4/4` extracted `os/*.nix` parity vs `nix 2.35.6`, `switch -> rollback -> boot -> gc` chaos cycle, negative checks, and isolated `unshare -rU chroot` self-containment test |
| Benchmarks & memory checks | `scripts/bench.sh` + `--guard`/`--ubsan`/`--asan` | `scripts/check.sh --sanitizers` | Release compile times, CLI throughput, peak RSS, and 3 native sanitizer lanes |

Run locally:

```sh
./scripts/check.sh              # check, lint, VM + native tests, CLI smoke, 72 golden/store/lib/lang + 105 integration + 80 diff fuzz + docs
./scripts/check.sh --sanitizers # also run --guard, --ubsan, --asan (all 440 tests), and VM fuzz lane (7/7)
./scripts/test_suite.sh --fuzz  # also run deterministic fuzz tests on the VM engine
./tests/os/run.sh               # BloodyOS rootfs determinism, parity, chaos switch/gc, chroot self-check
python3 ./scripts/diff_fuzz.py --eval-bin <path> --count 250 --seed 42
./scripts/bench.sh              # build time, CLI throughput, and peak RSS
```
