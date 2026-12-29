<p align="center">
  <img src="docs/assets/bloody-nix-logo.jpg" alt="bloody-nix logo" width="200" />
</p>

<h1 align="center">🩸 bloody-nix</h1>

<p align="center">
  An incremental port of <a href="https://github.com/NixOS/nix">Nix</a> (C++) to <a href="https://github.com/anomalyco/blood">Blood</a> — and a tiny declarative OS that boots on WSL2 and QEMU.<br/>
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

- **175 modules · 407 / 407 library tests** (`422 / 422` total workspace tests) across 7 library crates (`nix_util`, `nix_util_os`, `nix_store`, `nix_store_os`, `nix_expr`, `nix_builder`, `nix_fetchers`), `78` builtins, and zero C FFI in the pure crates.
- **Verified parity** vs `nix 2.35.6` — live 13-op `nix-daemon` RPC (`worker_protocol 1.38`), pure-Blood `bsqlite` DBs, exact NAR/SRI hashes, and `250/250` differential eval fuzz.
- **Vanilla BloodyOS** — only the Nix, minimal `nixpkgs`, and NixOS layers needed to boot a blazing-fast, declarative, reproducible base OS in Blood (`20M` WSL2 tarball, QEMU Linux `6.18.68` in `~3s`, 29-cmd zero-FFI `bloody-coreutils`, `bloody-init` live control socket, `0.56–9.23 ms` `bloody-switch rebuild`/`diff`, **6/6 bit-for-bit** double-bootstrap on Blood `0.0.26`).

## Status

| Phase | Scope | Status |
|---|---|---|
| Phase 1–5 | `libutil` foundations, CI, SHA-256/NAR, benchmarks, `bloody-nix-hash` | Complete |
| Phase 6 | 6.1–6.6 `nix_util` (`80`) · `nix_util_os` (`11`) · `nix_store` (`44`) · `nix_store_os` (`9`) · `nix_expr` (`23`) · `nix_builder` (`5`) · `nix_fetchers` (`4`) · `bloody-nix-eval` | 176 modules · 412 / 412 tests |
| Phase A–F | Store/DBs/daemon RPC, lazy eval, builder, fetchers, `bloody-switch`, `bloody-init`, `build_rootfs.sh` | Complete |
| Phase G | `tests/os/run.sh`, WSL2 + QEMU Linux `6.18.68` boot, `scripts/bootstrap_check.sh` | Complete (6/6 bit-for-bit self-hosting) |
| Phase H | Minimal userland, `fetch-cache`, 13-op `daemon_server`, 29-cmd zero-FFI `bloody-coreutils` | Complete |
| Phase I | Native Blood (`--native`) & JSON (`--json`) config, `.bloody-units/` cache, `diff`/reload plan, Blood `0.0.26` benchmarks | Complete |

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
