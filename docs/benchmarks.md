# Benchmarks

All microbenchmarks run on **Intel Core Ultra 7 258V** · `clang 21.1.8` · `blood 0.0.19` · `OpenSSL 3.5.9` · 3 interleaved processes × 5 runs (`n = 15` samples/metric) · identical digests/checksums verified across all binaries.

## Phase 4 — SHA-256 & NAR vs `clang++ -O3` + OpenSSL 3.5.9

Pure-Blood `std.crypto.sha256` + `nix_util.nar` + `nix_util.hash` vs `clang++ -O3 -lcrypto` (`EVP_Digest(..., EVP_sha256())`) + equivalent C++ `nix-archive-1` dump/parse.

**NAR fixture:** 32 regular files (1 KiB each, 1/4 executable) + 4 symlinks → `40,064 B` serialized NAR.

| Workload | C++ `-O3` + OpenSSL | Blood `--release` | Blood / C++ |
|---|---:|---:|---:|
| `sha256_1m` (200 × 1 MiB) | 71.67 ms (2,790.4 MiB/s) | **70.84 ms (2,823.1 MiB/s)** | **0.99× (1.01× faster)** |
| `sha256_32b` (200k × 32 B) | 54.33 ms (3.68 M/s) | **11.03 ms (18.13 M/s)** | **0.20× (4.93× faster)** |
| `nar_dump_hash` (2k × 40 KiB) | 64.32 ms (1,188.1 MiB/s) | **43.13 ms (1,771.9 MiB/s)** | **0.67× (1.49× faster)** |
| `nar_parse` (2k × 40 KiB) | **13.80 ms (5,535.6 MiB/s)** | 38.79 ms (1,969.8 MiB/s) | **2.81× slower** *(was 9.34× / 94.43 ms)* |

**Binary size:** Blood `--release` `187,608 B` (no `libcrypto` dependency) vs C++ `-O3 -lcrypto` `44,456 B`.

**Key findings:**
- Blood's `std.crypto.sha256` matches/beats OpenSSL 3.5.9 `EVP_Digest` on both 1 MiB streaming (1.01×) and 32-byte inputs (4.93×, avoiding `EVP_MD_CTX` setup overhead).
- Switching `serialise.blood` to bulk `push_bytes` and `nar.blood` `parse_dump` to a zero-copy cursor cut `nar_parse` from **94.43 ms (809.3 MiB/s)** down to **38.79 ms (1,969.8 MiB/s)** — a **2.43× speedup** (remaining 2.81× gap is per-node UTF-8/filename validation and `Vec` allocation vs C++ SSO `std::string`).

## Phase 1 — `BaseNix32` vs `upstream/nix/src/libutil/base-nix-32.cc`

Unmodified `base-nix-32.cc` compiled with `clang++ -O3 -std=c++23` (stub `nix/util/util.hh`, no `-march=native`). 16 distinct 32-byte digests, 100k warmup, 1M ops/run.

| Workload | C++ `-O3` | Blood `--release` | Blood / C++ |
|---|---:|---:|---:|
| `encode` (32 B → 52 chars) | 80.36 ms (12.44 M/s) | 90.44 ms (11.06 M/s) | 1.125× |
| `decode` (52 chars → 32 B) | 167.30 ms (5.98 M/s) | 179.64 ms (5.57 M/s) | 1.074× |
| `roundtrip` | 244.61 ms (4.09 M/s) | 263.64 ms (3.79 M/s) | 1.078× |

Notes from `blood profile`: both `encode` and `decode` perform **1 heap alloc (64 B) and 0 buffer copies** per op (C++ libstdc++ also heap-allocates since 52 B and 32 B exceed 15 B SSO). Blood keeps overflow, bounds, and `u8` shift-by-8 checks enabled in `--release`.

### Binary Size (`BaseNix32`)

| Binary | Unstripped | Stripped | `.text` |
|---|---:|---:|---:|
| C++ `clang++ -O3` | 22,880 B | 18,760 B | 10,730 B |
| Blood `--release` | 211,184 B | 211,184 B | 198,303 B |

### Check & Build Speed (median of 3)

| Command | Blood | C++ (`clang++ -O3`, stub header) |
|---|---:|---:|
| Check (clean, no cache) | 201.3 ms | 1,423.3 ms |
| Check (incremental, no-op) | 3.1 ms | — |
| Check (incremental, comment edit) | 11.1 ms | — |
| Build (clean, no cache) | 1,096.2 ms | 1,688.8 ms |
| Build (fresh dir, warm obj cache) | 741.9 ms | — |
| Build (incremental, 1 edit) | 137.6 ms | 476.2 ms |

## Scope

End-to-end filesystem I/O, store DB/daemon throughput, Nix evaluation/GC, and compression FFI are not benchmarked yet.
