# Benchmarks

## Blood `0.0.23` CLI & Binary Snapshot vs `nix 2.35.6`

Measured on NixOS-WSL · `blood 0.0.23 (#304e45c1)` · `nix 2.35.6` · `clang 21.1.8` (single warm-up run followed by `n = 20–50` sequential invocations; measures process startup + execution, not long-running throughput).

| Workload | `nix 2.35.6` | `bloody-nix` (`--release`) | Ratio |
|---|---:|---:|---:|
| `eval --json --expr ...` (`50×`) | 17.90 ms/call | **0.69 ms/call** | **25.9× faster** |
| `hash path --type sha256 --sri os/modules` (`50×`) | 17.04 ms/call | **0.63 ms/call** | **27.0× faster** |
| `hash path --type blake3 --sri os/modules` (`50×`) | *(flag disabled by default)* | **0.59 ms/call** | — |
| `store ping` (`20×`, live daemon RPC) | 22.37 ms/call | **3.76 ms/call** | **5.9× faster** |

### Release Build Times, Peak RSS & Binary Sizes (`scripts/bench.sh`)

| Binary | Size | Build (`--release`) | Peak RSS |
|---|---:|---:|---:|
| `bloody-nix-hash` | 376K | 2,779.7 ms | 676,508 KB |
| `bloody-init` | 428K | 3,039.7 ms | 736,120 KB |
| `bloody-nix-store` | 604K | 714.5 ms *(warm)* | 110,008 KB |
| `bloody-nix-eval` | 1,021K | 3,764.4 ms | 775,028 KB |
| `bloody-switch` | 1,128K | 4,136.5 ms | 761,128 KB |

### BloodyOS Boot & Artifact Sizes

- **WSL2 rootfs (`bloodyos-wsl-x86_64.tar.gz`):** `16M` compressed (bit-for-bit reproducible; includes 5 Blood control-plane binaries, `curl`, `ip`, CA bundle, `grep`/`sed`/`awk`/`find`/`xargs`/`tar`/`gzip`, GNU `coreutils`, `mount`, static `busybox` `ash`, and glibc runtime libs).
- **QEMU Linux `6.18.68` (`-cpu max`):** `2.97s` from kernel boot to `BloodyOS init ready (PID 1)` and interactive `# ` serial shell.

---

## Historical Micro-Benchmarks (`blood 0.0.19`)

Measured on **Intel Core Ultra 7 258V** · `clang 21.1.8` · `blood 0.0.19` · `OpenSSL 3.5.9` · 3 interleaved processes × 5 runs (`n = 15` samples/metric). Identical digests and checksums verified across all binaries.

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

**Takeaways:**
- `std.crypto.sha256` beats OpenSSL 3.5.9 `EVP_Digest` on both 1 MiB streaming (1.01×) and 32-byte inputs (4.93×, avoiding `EVP_MD_CTX` setup overhead).
- Bulk `push_bytes` in `serialise.blood` and the zero-copy parser cursor in `nar.blood` cut `nar_parse` from **94.43 ms (809.3 MiB/s)** to **38.79 ms (1,969.8 MiB/s)** — a **2.43× speedup**.

## Phase 1 — `BaseNix32` vs `upstream/nix/src/libutil/base-nix-32.cc`

Unmodified `base-nix-32.cc` compiled with `clang++ -O3 -std=c++23` (stub `nix/util/util.hh`, no `-march=native`). 16 distinct 32-byte digests, 100k warmup, 1M ops/run.

| Workload | C++ `-O3` | Blood `--release` | Blood / C++ |
|---|---:|---:|---:|
| `encode` (32 B → 52 chars) | 80.36 ms (12.44 M/s) | 90.44 ms (11.06 M/s) | 1.125× |
| `decode` (52 chars → 32 B) | 167.30 ms (5.98 M/s) | 179.64 ms (5.57 M/s) | 1.074× |
| `roundtrip` | 244.61 ms (4.09 M/s) | 263.64 ms (3.79 M/s) | 1.078× |

Both `encode` and `decode` perform **1 heap alloc (64 B) and 0 buffer copies** per op while keeping overflow, bounds, and `u8` shift-by-8 checks enabled in `--release`.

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

## Not Yet Benchmarked

Large-tree filesystem I/O, BLAKE3 (`std.hash.Blake3`) vs C `libblake3`, Ed25519 vs OpenSSL, large `nixpkgs`-scale evaluation/GC, and `std.compress.zstd`.
