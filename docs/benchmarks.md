# Benchmarks

## Blood `0.0.30` vs `0.0.26` vs `nix 2.36.1+1` (`2027-01-02` · `clang 23.1.7` · `--release --lto thin`)

Measured on NixOS-WSL (`30×` median for Blood CLIs/no-ops, `15×` median for `nix 2.36.1+1` baseline; startup + execution):

| Metric | Blood `0.0.26` | Blood `0.0.30` | Change / vs `nix 2.36.1+1` |
| --- | ---: | ---: | --- |
| `bloody-nix-hash` size | 376.6 KiB | 382.1 KiB | `+1.5%` |
| `bloody-nix-eval` size | 2,031.0 KiB | **1,840.8 KiB** | **`-9.4%`** |
| `bloody-nix-store` size | 8,615.2 KiB | **7,760.1 KiB** | **`-9.9%`** |
| `bloody-switch` size | 2,446.8 KiB | **2,023.0 KiB** | **`-17.3%`** |
| `bloody-init` size | 539.5 KiB | **334.3 KiB** | **`-38.0%`** |
| `eval --expr` (let/list) | 1.16 ms | **0.92 ms** | **`-20.7%` · `27.9×` vs `nix` (25.68 ms)** |
| `eval --expr` (`fromTOML`) | 1.18 ms | **0.94 ms** | **`-20.3%` · `27.1×` vs `nix` (25.46 ms)** |
| `eval --file wsl-x86_64/config.nix` | 1.59 ms | **1.29 ms** | **`-18.9%` · `19.9×` vs `nix` (25.69 ms)** |
| `hash path sha256 crates/nix-builder` | 1.42 ms | **1.01 ms** | **`-28.9%` · `22.9×` vs `nix` (23.13 ms)** |
| `bloody-coreutils true` | 0.90 ms | **0.73 ms** | **`-18.9%`** |
| `bloody-switch rebuild --native` cold | 17.03 ms | **10.67 ms** | **`-37.3%`** |
| `bloody-switch rebuild --native` no-op | 1.56 ms | **0.87 ms** | **`-44.2%`** |

*(Trade-off: cold `--lto thin` compile time is ~2–3× slower on `v0.0.30`.)*

## Earlier Snapshot (`2026-12-30` · `blood 0.0.26` vs `nix 2.36.1+1` · `clang 23.1.7` · `--release --lto thin`)

Measured on NixOS-WSL (`30×` median for CLIs/coreutils/no-ops, `10×` for `build` and Nix rebuild baseline; startup + execution):

| Workload | Baseline (`nix` / GNU) | Blood `0.0.26` | Ratio |
|---|---:|---:|---:|
| `eval --json --expr` (let/map/fold) | 37.78 ms | **1.59 ms** | **23.8× faster** |
| `eval --json --expr` (`match` + `fromTOML`) | 37.44 ms | **1.47 ms** | **25.5× faster** |
| `eval --json --file wsl-x86_64/config.nix` | 39.65 ms | **1.92 ms** | **20.7× faster** |
| `hash path --type sha256 --sri os/modules` | 29.55 ms | **0.86 ms** | **34.3× faster** |
| `wc -l` (600-line pipe) | 2.16 ms | **0.87 ms** | **2.5× faster** |
| `sort -u` (600-line pipe) | 2.18 ms | **1.07 ms** | **2.0× faster** |
| `grep -E 'alpha.*[0246]$'` (600-line, compile-once) | 2.22 ms | **1.20 ms** *(was 6.95 ms)* | **1.8× faster** *(5.8× fix)* |
| `tar -tzf` (20 files) | 2.95 ms | **1.00 ms** | **3.0× faster** |
| `gunzip -c` (~144 KiB stdin) | 0.93 ms | **0.94 ms** | **1.0× parity** |
| `gzip -c` (~144 KiB stdin) | **1.66 ms** | 1.93 ms | 0.9× |
| `bloody-switch rebuild` cold (`.nix`) | 56.92 ms | **11.22 ms** | **5.1× faster** |
| `bloody-switch rebuild` no-op (`.nix` / `--json` / `--native`) | 56.92 ms | **1.63 / 1.05 / 1.17 ms** | **34.9× / 54.1× / 48.7×** |
| `bloody-nix-store build` cold / warm skip | — | **91.52 / 1.80 ms** | unsandboxed |
| `bloody-nix-store build` sandboxed cold / hit | — | **160.94 / 1.78 ms** | `unshare` + `pivot_root` |

## Earlier Blood `0.0.26` (`--release --lto thin`) vs `nix 2.35.6`

Measured on NixOS-WSL · `blood 0.0.26 (#9278c48e, store vintage #33f2e756)` · `nix 2.35.6` · `clang 21.1.8` (single warm-up run followed by `n = 30` sequential invocations for CLIs/coreutils, `n = 10` for the Nix rebuild baseline; measures process startup + execution).

| Workload | Baseline (C++ / GNU) | `bloody-nix` (`--lto thin`) | Ratio |
|---|---:|---:|---:|
| `eval --json --expr ...` (`30×`) | 19.23 ms *(`nix 2.35.6`)* | **0.50 ms** *(med)* | **38.7× faster** |
| `eval --json --file os/targets/wsl-x86_64/config.nix` (`30×`) | 18.98 ms *(`nix 2.35.6`)* | **0.76 ms** *(med)* | **24.9× faster** |
| `hash path --type sha256 --sri os/modules` (`30×`) | 18.66 ms *(`nix 2.35.6`)* | **0.53 ms** *(med)* | **35.5× faster** |
| `wc -l` (`600`-line pipe, `30×`) | 1.33 ms *(GNU `coreutils`)* | **0.46 ms** *(`bloody-coreutils`)* | **2.9× faster** |
| `sort -u` (`600`-line pipe, `30×`) | 1.44 ms *(GNU `coreutils`)* | **0.58 ms** *(`bloody-coreutils`)* | **2.5× faster** |

### Rebuild Benchmarks: `bloody-switch rebuild` vs `nix eval` + `/etc` + `nix hash path`

Compares end-to-end `bloody-switch rebuild` (evaluating config, rendering & content-addressing 12 `/etc` files into `<store>/.bloody-units/`, hard-linking generation tree, switching profile + `/etc` symlinks) against an equivalent Python loop calling `nix eval --json --file`, writing 11 `/etc` files, and running `nix hash path --type sha256`:

| Mode | Median / Run | vs Nix Baseline (`37.06 ms`) | Unit Cache / Notes |
|---|---:|---:|---|
| `nix eval` + write 11 `/etc` + `nix hash path` (`10×`) | 37.06 ms | 1.0× | baseline (no profile/symlink swap) |
| `bloody-switch rebuild` cold (`.nix`) | **7.78 ms** | **4.8× faster** | full gen 1 build + link |
| `bloody-switch rebuild` 1-field edit (`.nix`, hostname) | **6.24 ms** | **5.9× faster** | incremental hard-link reuse |
| `bloody-switch rebuild` no-op (`.nix`, `30×`) | **0.84 ms** | **44.0× faster** | skips writes & links |
| `bloody-switch rebuild` no-op (`--native`, `30×`) | **0.51 ms** | **72.3× faster** | zero `.nix` evaluation |

### Blood `0.0.26` `std` Module Micro-Benchmarks (`--release`, `std.perf.now_ns`)

Measured via standalone Blood `0.0.26` scratch harness (single `--release` run; identical outputs verified for `base64` and `scan_1MiB` hit counts):

| Workload | Baseline | Blood `0.0.26` `std` | Ratio / Decision |
|---|---:|---:|---|
| `base64` encode (`200 × 4 KiB`, `200` allocs) | 1.06 ms *(hand-rolled)* | **0.05 ms** *(`std.enc.base64_str`)* | **20.9× faster — adopted** |
| `4,096` `[u8; 32]` index (`10k` lookups) | 6.14 ms *(linear scan)* | **0.17 ms** *(`std.MmapTable`, `264 ns` open, `197 KB`)* | **35.3× faster — adopted (`nix_store_os.mmap_index`)** |
| `1,024` `[u8; 32]` index (`2k` lookups) | — | **34.5 µs** *(`std.MmapTable`, `191 ns` open, `50,248 B`, `17 ns/op`)* | **Adopted in `nix_store_os.mmap_index`** |
| `1 MiB` Nix32 ref scan (`12,336` hits, `0` allocs) | **0.53 ms** *(right-to-left skip)* | 3.60 ms *(`std.bytes.ByteSet.find_first_not`)* | **6.8× slower — kept scalar** |
| `50k` alloc + read | **13.6 µs** *(`Vec`)* | 15.1 µs *(`std.arena.Arena`)* | **Tied — kept `Vec` arenas** |

### Release Build Times & Binary Sizes (Blood `0.0.26`, `--release --lto thin`, warm deps)

| Binary | Size | Build Time |
|---|---:|---:|
| `bloody-nix-hash` | 370.9 KiB *(379,792 B)* | 758.5 ms |
| `bloody-coreutils` | 436.3 KiB *(446,768 B)* | 844.9 ms |
| `bloody-init` | 473.6 KiB *(484,984 B)* | 960.5 ms |
| `bloody-nix-eval` | 925.9 KiB *(948,096 B)* | 955.6 ms |
| `bloody-switch` | 1,061.1 KiB *(1,086,528 B)* | 1,577.1 ms |
| `bloody-nix-store` | 6,059.7 KiB *(6,205,144 B)* | 2,761.0 ms *(incl. `bsqlite`, `daemon_server`, `nix-fetchers`)* |

Peak RSS across the build subprocess set: `922,636 KB` (`max child`).

### BloodyOS Boot & Artifact Sizes

- **WSL2 rootfs (`bloodyos-wsl-x86_64.tar.gz`):** `24 MB` compressed (reproducible; includes 6 Blood binaries incl. `61` `bloody-coreutils` applets & `bloody-nix-store` with embedded pure-Blood `bsqlite`, remaining host tools, `curl`, `ip`, CA bundle, GNU `coreutils`, `mount`, static `busybox` `ash`, and glibc runtime libs). Optional `bloodyos-wsl-x86_64-dev.tar.gz`: `154 MB` (adds `bash`, `git` + `libexec/git-core`, `node`, full `python3`, `/usr/bin/env`, `/mnt/c`, and glibc FHS loader links).
- **QEMU Linux `6.18.68` (`-cpu max`):** `2.97s` from kernel boot to `BloodyOS init ready (PID 1)` and interactive `# ` serial shell.

---

## Historical Benchmarks

### Blood `0.0.23` CLI Snapshot vs `nix 2.35.6`

- `eval --json --expr` (`50×`): `0.69 ms/call` vs `17.90 ms/call` (`25.9× faster`)
- `hash path --type sha256` (`50×`): `0.63 ms/call` vs `17.04 ms/call` (`27.0× faster`)
- `hash path --type blake3` (`50×`): `0.59 ms/call`
- `store ping` (`20×`, live daemon RPC): `3.76 ms/call` vs `22.37 ms/call` (`5.9× faster`)

### Historical Micro-Benchmarks (`blood 0.0.19`)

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

## CI Pipeline Speedup (`build-once` + `~/.cache/blood/objs` + Parallel `test_suite`)

Measured on GitHub Actions (`ubuntu-latest`): PR #25 (cold, old DAG) vs PR #31 (fully warm `main` object caches, new DAG).

| Job | Before (PR #25) | After Warm Cache (PR #31) | Speedup |
|---|---:|---:|---:|
| `verify` | `7m11s` | **`1m41s`** | **`4.3×`** |
| `qemu-boot` | `2m45s` | **`41s`** | **`4.0×`** |
| `sanitizers (asan)` | `5m37s` | **`53s`** | **`6.4×`** |
| `sanitizers (ubsan)` | `3m19s` | **`54s`** | **`3.7×`** |
| `sanitizers (guard)` | `2m46s` | **`58s`** | **`2.9×`** |
| `vm-tests` | *(blocked `verify`)* | **`50s`** | parallel |
| `build-bins` | *(3× duplicated)* | **`1m53s`** | built once |
| `os-e2e` | `6m49s` | **`4m11s`** | **`1.6×`** |

After gating the self-hosting check (rebuild all 6 binaries identically) to `main`/nightly/`workflow_dispatch` (PR #36), full 10/10 PR CI wall-clock dropped to **`2m57s`** (`build-bins` **`50s`**, `os-e2e` **`31s`** — **`14.4×`** faster than `7m25s`, `qemu-boot` **`43s`**, `guard` **`47s`**, `vm-tests` **`54s`**, `ubsan` **`59s`**, `asan` **`1m09s`**, `verify` **`1m39s`**).

Local `scripts/test_suite.sh`: **`37s → 20s`** (parallel `coreutils` + `diff_fuzz`). `thunk_eval` `PrimOpId` O(1) enum jump table (PR #28, interleaved median of 11): `foldl'`+`isInt` **`12.12 ms → 8.68 ms` (`-28.4%`)**, `foldl'`+`+` **`6.04 ms → 5.65 ms` (`-6.5%`)**.

PR #41 CI (`53281653307`, warm `v0.0.30` caches): `Detect Changes` `4s`, `Build Binaries` `1m07s`, `BloodyOS E2E` **`27s`**, `QEMU Boot` **`43s`**, `VM Tests` `49s`, `Checks & Nix Parity` **`1m18s`**, `Sanitizers (fuzz/ubsan/guard/asan)` `29s`/`53s`/`1m06s`/`1m09s`.

### Blood `0.0.30` Mark-Set & Integer-Map Micro-Benchmarks (`n = 4,096`, `100` rounds, `--release`)

| Data Structure | Time (`100` rounds) | Ratio / Decision |
|---|---:|---|
| `Vec<bool>` | `350 µs` | baseline |
| `std.BitSet` | **`248 µs`** | **`1.4×` faster, `8×` denser — adopted in `daemon_server` GC `order_dead_for_delete`** |
| `std.IdSet` | `380 µs` | `1.1×` slower than `Vec<bool>` for dense `N` — skipped |
| `std.BTreeMap<u32, u64>` | `46,765 µs` | baseline |
| `std.Map<u32, u64>` | **`1,982 µs`** | **`23.6×` faster — adopted for `thunk_eval.thunk_pos`** |
| `Vec<Option<u64>>` | **`528 µs`** | **`88.6×` faster (dense tables only)** |

## Not Yet Benchmarked

Large-tree filesystem I/O, BLAKE3 (`std.hash.Blake3`) vs C `libblake3`, Ed25519 vs OpenSSL, large `nixpkgs`-scale evaluation/GC, and `std.compress.zstd`.
