<p align="center">
  <img src="docs/assets/bloody-nix-logo.jpg" alt="bloody-nix logo" width="200" />
</p>

<h1 align="center">🩸 bloody-nix</h1>

<p align="center">
  Nix rewritten in <a href="https://github.com/anomalyco/blood">Blood</a> — powering <strong>BloodyOS</strong>, a fast, declarative, reproducible OS for WSL2 and QEMU.<br/>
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

## Why bloody-nix?

- **Nix without C++:** A memory-safe reimplementation of Nix's evaluator, store, hashing, daemon, and Linux sandbox builder — with zero C FFI in the pure core and parity tested directly against upstream Nix.
- **Declarative OS, zero `.nix` at runtime:** **BloodyOS** boots on WSL2 (`24 MB` tarball) and QEMU (`~3s`), supports atomic generations and instant rollbacks, ships `61` pure-Blood coreutils, and uses typed `config.blood` + `bloody.lock` instead of runtime `.nix` files.
- **Self-hosting & fast:** BloodyOS rebuilds all 6 of its own binaries inside itself with identical SHA-256 checksums, evaluates expressions up to **28× faster** than C++ Nix, and ships an optional `wsl-x86_64-dev` image for headless dev servers like Antigravity.

## Speed

Measured on NixOS-WSL (`--release --lto thin`, cold process startup + execution; full methodology in [docs/benchmarks.md](docs/benchmarks.md)):

| Workload | C++ Nix | Blood | Speedup |
|---|---:|---:|---:|
| `eval --expr` (`let`/list) | `25.68 ms` | **`0.92 ms`** | **`27.9×` faster** |
| `eval --expr` (`fromTOML`) | `25.46 ms` | **`0.94 ms`** | **`27.1×` faster** |
| `eval --file wsl-x86_64/config.nix` | `25.69 ms` | **`1.29 ms`** | **`19.9×` faster** |
| `hash path sha256 crates/nix-builder` | `23.13 ms` | **`1.01 ms`** | **`22.9×` faster** |
| `bloody-switch rebuild --native` (cold / no-op) | — | **`10.67` / `0.87 ms`** | instant rollbacks |

## Try It

On Windows PowerShell (downloads `bloodyos-wsl-x86_64.tar.gz` from [Releases](https://github.com/shanmukha-sai-chinnam/bloody-nix/releases/latest) into `$HOME\Downloads` so it works even from `C:\WINDOWS\System32`):

```powershell
curl.exe -fsSL -o "$HOME\Downloads\bloodyos-wsl-x86_64.tar.gz" `
  https://github.com/shanmukha-sai-chinnam/bloody-nix/releases/latest/download/bloodyos-wsl-x86_64.tar.gz
wsl --import BloodyOS C:\BloodyOS "$HOME\Downloads\bloodyos-wsl-x86_64.tar.gz"
wsl -d BloodyOS
```

On Linux (dev shell & building locally):

```sh
nix develop                              # or: nix-shell
./scripts/check.sh                       # checks, tests, CLIs, live Nix parity, audit
./scripts/build_rootfs.sh --target wsl-x86_64
./scripts/build_rootfs.sh --target wsl-x86_64-dev   # adds bash, git, node, python3, glibc links
```

## At a Glance

- **187 modules · 458 / 458 library tests** · **113 builtins** · **61 coreutils applets** · **300/300** fuzz parity vs upstream Nix · **24 MB** base WSL2 rootfs · **0** runtime `.nix` files.
- **No `nixpkgs` migration:** deliberately scoped to the Linux x86_64 Nix core and a lean Blood-native base OS (kernel, `glibc`, `clang`/`lld`, `busybox ash`, `ip`, and audited TLS/crypto remain at the system boundary).

## Docs

- [Getting Started](docs/getting-started.md) — setup, CLI reference, WSL2 & QEMU boot guides
- [Roadmap](docs/roadmap.md) — live task tracker, phase history, and upstream C++ inventory
- [Architecture](docs/architecture.md) — layout, crate boundaries, and design differences from C++ Nix
- [Benchmarks](docs/benchmarks.md) — Nix vs Blood timings, CI speedups, and rootfs sizes
- [Specs](spec/syntax.md) — language/builtins & [store path / NAR / `.drv` format](spec/store-paths.md)
- [Testing](tests/README.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [AGENTS.md](AGENTS.md)

## License

[LGPL-2.1-or-later](LICENSE), matching upstream [NixOS/nix](https://github.com/NixOS/nix). Security reports: [SECURITY.md](SECURITY.md).
