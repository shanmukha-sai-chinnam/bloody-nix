<p align="center">
  <img src="docs/assets/bloody-nix-logo.jpg" alt="bloody-nix logo" width="200" />
</p>

<h1 align="center">🩸 bloody-nix</h1>

<p align="center">
  A port of <a href="https://github.com/NixOS/nix">Nix</a> (C++) to <a href="https://github.com/anomalyco/blood">Blood</a> — powering BloodyOS, a fast declarative OS in pure Blood for WSL2 and QEMU.<br/>
  <sub>Ported with <a href="https://antigravity.google/">Antigravity 2.x</a> · Helium</sub>
</p>

<p align="center">
  <a href="https://github.com/shanmukha-sai-chinnam/bloody-nix/actions/workflows/ci.yml">
    <img src="https://github.com/shanmukha-sai-chinnam/bloody-nix/actions/workflows/ci.yml/badge.svg" alt="CI" />
  </a>
  <a href="https://github.com/shanmukha-sai-chinnam/bloody-nix/releases/latest">
    <img src="https://img.shields.io/github/v/release/shanmukha-sai-chinnam/bloody-nix?style=flat&color=9e0014" alt="Latest Release" />
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/license-LGPL--2.1--or--later-4c1?style=flat" alt="License" />
  </a>
</p>

## Highlights

- **184 modules · 452 / 452 library tests** across 7 library crates (`nix_util`, `nix_util_os`, `nix_store`, `nix_store_os`, `nix_expr`, `nix_builder`, `nix_fetchers`), `113` builtins (incl. POSIX ERE `match`/`split` via `pkg/regex`, `fromTOML` via `pkg/toml`, `filterSource`/`path`, `parseFlakeRef`/`flakeRefToString`), and zero C FFI in the pure crates.
- **Verified parity** vs upstream Nix (`nix_util.version.NIX_PARITY_VERSION`) — 20-op Blood-native `nix-daemon` RPC (`worker_protocol 1.38`, incl. kernel-sandboxed `BuildDerivation`), pure-Blood `bsqlite` DBs + checksum-verified `std.MmapTable` index, `gzip`/`zstd`/`brotli`/`xz` compression, exact NAR/SRI hashes, and `300/300` `diff_fuzz.py` parity.
- **Vanilla BloodyOS** — only the Nix, minimal `nixpkgs`, and NixOS layers needed to boot a declarative, reproducible base OS in Blood (`24M` WSL2 tarball + optional `wsl-x86_64-dev` Antigravity target, QEMU Linux `6.18.68` in `~3s`, **53** zero-FFI `bloody-coreutils` applets, Blood `bloody-stage1`, kernel `unshare`+`pivot_root` sandbox builder, `bloody-init` live control socket, **6/6 bit-for-bit** double-bootstrap on the pinned Blood toolchain in [`.github/workflows/ci.yml`](.github/workflows/ci.yml)).

## Benchmarks (Current Snapshot in [docs/benchmarks.md](docs/benchmarks.md))

Measured on NixOS-WSL (`--release --lto thin`, process startup + execution; historical rows preserved in [docs/benchmarks.md](docs/benchmarks.md)):

| Workload | Baseline (C++ / GNU) | Blood `0.0.30` | Speedup |
|---|---:|---:|---:|
| `eval --expr` (let/list) | `25.68 ms` (`nix 2.36.1+1`) | **`0.92 ms`** | **`27.9×` faster** |
| `eval --expr` (`fromTOML`) | `25.46 ms` (`nix 2.36.1+1`) | **`0.94 ms`** | **`27.1×` faster** |
| `eval --file wsl-x86_64/config.nix` | `25.69 ms` (`nix 2.36.1+1`) | **`1.29 ms`** | **`19.9×` faster** |
| `hash path sha256 crates/nix-builder` | `23.13 ms` (`nix 2.36.1+1`) | **`1.01 ms`** | **`22.9×` faster** |
| `bloody-switch rebuild --native` cold / no-op | — | **`10.67` / `0.87 ms`** | vs `17.03` / `1.56 ms` on `0.0.26` |

## Status

| Phase | Scope | Status |
|---|---|---|
| Phase 1–5 | `libutil` foundations, CI, SHA-256/NAR, benchmarks, `bloody-nix-hash` | Complete |
| Phase 6 | 6.1–6.6 `nix_util` (`85`) · `nix_util_os` (`12`) · `nix_store` (`44`) · `nix_store_os` (`9`) · `nix_expr` (`23`) · `nix_builder` (`5`) · `nix_fetchers` (`6`) · `bloody-nix-eval` | 184 modules · 452 / 452 tests |
| Phase A–F | Store/DBs/daemon RPC, lazy eval, builder, fetchers, `bloody-switch`, `bloody-init`, `build_rootfs.sh` | Complete |
| Phase G | `tests/os/run.sh`, WSL2 + QEMU Linux `6.18.68` boot, `scripts/bootstrap_check.sh` | Complete (6/6 bit-for-bit self-hosting) |
| Phase H | Minimal userland, `fetch-cache`, 13-op `daemon_server`, 29-cmd zero-FFI `bloody-coreutils` | Complete |
| Phase I | Native Blood (`--native`) & JSON (`--json`) config, `.bloody-units/` cache, `diff`/reload plan, benchmarks | Complete |
| Phase J | Live `--reload` IPC, 20-op writable `daemon_server` (incl. `BuildDerivation`), stdin/POSIX `bloody-coreutils`, `unshare`+`pivot_root` sandbox | Complete |
| Wave K | Pure-Blood `pkg/regex` (`nix_util.regex_util`), `builtins.match`/`split`, `grep -E`/`-i`/`-v`/`-n`, `std.MmapTable` benchmark | Complete |
| Wave L | Pure-Blood `pkg/tar` writer, `pkg/zip`, `pkg/git` (`git_fetcher`), unified `archive_fetcher`, `bloody-nix-store fetch-archive` / `fetch-git` | Complete |

### Focused Scope (No `nixpkgs` Migration)

Goal: finish the **Nix language port** and a **working Blood-only base OS** — explicitly excluding `nixpkgs`.

| Milestone | Scope | Status |
|---|---|---|
| **M1 — Nix Language Core** | `NIX_PATH`, context/file/TOML/flake-ref builtins (`110/116` builtins) | **Complete** (offline core) |
| **M2 — Eval → Build OS Loop** | `bloody-nix-store build <file.nix\|file.drv>` (recursive `input_drvs` DAG), `os/targets/*/config.blood`, `os/bloody.lock`, `bloody-switch init-config`, `0` runtime `*.nix` in shipped BloodyOS | **Complete** |
| **M3 — Pure-Blood Rootfs Shrink** | `bloody-coreutils` (**52/52** applets incl. `tar`/`gzip`/`xz`/`zstd`/`diff`/`cmp`/`find`/`sed`/`xargs`) + Blood `bloody-stage1` | **Complete** |

**Kept as system boundary:** Linux kernel, `glibc`, `clang`/`lld`, TLS/crypto (`curl`/`openssl`/`ssh` — frozen), `busybox ash`, `ip`/`dhcpcd`.

## Quick Start

```sh
nix develop                  # dev shell (or: nix-shell)
./scripts/check.sh           # full check, lint, VM + native tests, CLIs, diff suite, docs
./scripts/build_rootfs.sh --target wsl-x86_64
```

On Windows PowerShell (download `bloodyos-wsl-x86_64.tar.gz` from [Releases](https://github.com/shanmukha-sai-chinnam/bloody-nix/releases/latest)):

```powershell
wsl --import BloodyOS C:\BloodyOS .\bloodyos-wsl-x86_64.tar.gz
wsl -d BloodyOS
```

See [Getting Started](docs/getting-started.md) for the full CLI list, WSL2 smoke tests (`rebuild`, `curl` HTTPS, `rollback`), QEMU `bzImage` launch flags, and sanitizer/fuzz commands.

## Docs

- [Getting Started](docs/getting-started.md) — setup, packages & CLIs, WSL2 & QEMU boot guides
- [Roadmap](docs/roadmap.md) — phase breakdown, upstream C++ inventory, and remaining work
- [Architecture](docs/architecture.md) — layout, conventions, and intentional C++ differences
- [Specs](spec/syntax.md) — Nix syntax/builtins and [store path / NAR / `.drv` rules](spec/store-paths.md)
- [Testing](tests/README.md) · [Benchmarks](docs/benchmarks.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [AGENTS.md](AGENTS.md)

## License

[LGPL-2.1-or-later](LICENSE), matching upstream [NixOS/nix](https://github.com/NixOS/nix) (`1e58ec10a440517a3ff81decac8d501f369ac3d6`). Report issues via [SECURITY.md](SECURITY.md).
