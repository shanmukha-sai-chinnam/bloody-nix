# Benchmarks

Microbenchmark comparing `nix_util.base_nix32` (verbatim) against unmodified `upstream/nix/src/libutil/base-nix-32.cc` compiled with `clang++ -O3 -std=c++23` (stub `nix/util/util.hh` for `FormatError`, no `-march=native`).

**Setup:** Intel Core Ultra 7 258V · `clang 21.1.8` · `blood 0.0.19` · 16 distinct 32-byte digests · 100k warmup · 1M ops × 5 runs × 3 interleaved processes (`n = 15`) · checksums matched exactly across all binaries.

## Throughput (1M ops, median)

| Workload | C++ `-O3` | Blood `--release` | Blood / C++ |
|---|---:|---:|---:|
| `encode` (32 B → 52 chars) | 80.36 ms (12.44 M/s) | 90.44 ms (11.06 M/s) | 1.125× |
| `decode` (52 chars → 32 B) | 167.30 ms (5.98 M/s) | 179.64 ms (5.57 M/s) | 1.074× |
| `roundtrip` | 244.61 ms (4.09 M/s) | 263.64 ms (3.79 M/s) | 1.078× |

Notes from `blood profile`:
- Both `encode` and `decode` perform **1 heap alloc (64 B) and 0 buffer copies** per op (C++ libstdc++ also heap-allocates because 52 B and 32 B exceed 15 B SSO).
- Blood keeps overflow, bounds, and `u8` shift-by-8 checks enabled in `--release`; `decode` also uses a 5-branch range lookup instead of C++'s 256-byte table.

## Binary Size

| Binary | Unstripped | Stripped | `.text` |
|---|---:|---:|---:|
| C++ `clang++ -O3` | 22,880 B | 18,760 B | 10,730 B |
| Blood `--release` | 211,184 B | 211,184 B | 198,303 B |

Blood statically links its runtime (only dynamic deps: `libc.so.6`, `ld-linux-x86-64.so.2`).

## Check & Build Speed (median of 3)

| Command | Blood | C++ (`clang++ -O3`, stub header) |
|---|---:|---:|
| Check (clean, no cache) | 201.3 ms | 1,423.3 ms |
| Check (incremental, no-op) | 3.1 ms | — |
| Check (incremental, comment edit) | 11.1 ms | — |
| Build (clean, no cache) | 1,096.2 ms | 1,688.8 ms |
| Build (fresh dir, warm obj cache) | 741.9 ms | — |
| Build (incremental, 1 edit) | 137.6 ms | 476.2 ms |

## Scope

Only `base_nix32` has been benchmarked so far. Full Nix comparisons (hashing, NAR, evaluator, store I/O) wait until those subsystems are ported.
