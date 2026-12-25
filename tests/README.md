# `bloody-nix` Language & Store Test Suite

Six-layer verification strategy tailored to `bloody-nix`:

| Layer | Location | Runner |
|---|---|---|
| Lexer & parser unit tests | `crates/nix-expr/*_tests.blood` | `blood test --release` |
| Golden snapshots | `tests/eval/*.{nix,out,json}`, `tests/store/*.{drv,expected-path}` | `scripts/test_suite.sh` |
| Negative / span-error tests | `tests/parse/err_*.{nix,err}`, `tests/eval/err_*.{nix,err}` | `scripts/test_suite.sh` |
| Differential tests vs `nix 2.35.6` | `tests/eval/*.nix` (stdout + `--json` + exit code) & `bloody-nix-hash` vs `nix hash` | `scripts/test_suite.sh` |
| Property & fuzz tests | `crates/*/fuzz_tests.blood` + `blood test --fuzz` | `scripts/check.sh` / `scripts/test_suite.sh --fuzz` |
| Benchmarks & memory checks | `scripts/bench.sh` + `--guard` / `--ubsan` / `--asan` | `scripts/check.sh --sanitizers` |

Run locally:

```sh
./scripts/test_suite.sh          # golden, negative span, differential vs nix, lib/*.nix syntax check
./scripts/test_suite.sh --fuzz   # also run deterministic fuzz tests on the VM engine
./scripts/bench.sh               # build time, CLI throughput, and peak RSS
```
