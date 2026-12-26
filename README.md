<p align="center">
  <img src="docs/assets/bloody-nix-logo.jpg" alt="bloody-nix logo" width="220" />
</p>

<h1 align="center">🩸 bloody-nix</h1>

<p align="center">
  An incremental port of <a href="https://github.com/NixOS/nix">Nix</a> (C++) to <a href="https://github.com/anomalyco/blood">Blood</a>.<br/>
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

## Status

| Phase | Scope | Status |
|---|---|---|
| Phase 1–5 | `libutil` easy/medium, CI, SHA-256/NAR, benchmarks, `bloody-nix-hash` | Complete |
| Phase 6 | 6.1–6.6 `nix_util` (`80`) · `nix_util_os` (`11`) · `nix_store` (`44`) · `nix_store_os` (`8`) · `nix_expr` (`23`) · `nix_builder` (`4`) · `nix_fetchers` (`4`) · `bloody-nix-eval` | 174 modules · 405 / 405 tests |
| Phase A | Store engine, pure-Blood `bsqlite` DBs, OS layer, GC & live `nix-daemon` RPC | Complete |
| Phase B | Lazy evaluator (`thunk_eval`), `StringContext`, multi-output/`__structuredAttrs` drvs, `import`, floats, byte strings | Nearly complete (B.1–B.5 done; B.6 nightly/tsan left) |
| Phase C–E | `nix-builder`, zero-FFI `nix-fetchers`, `bloody-switch` + `os/modules/` | Complete |
| Phase F | `bloody-init`, `os/pkgs/` (`19` pkgs), `os/targets/{qemu,wsl}-x86_64`, `build_rootfs.sh` | Complete |
| Phase G | Self-hosting harness (`tests/os/run.sh`), chroot self-containment & WSL2 rootfs | WSL2 booted; E2E passing (QEMU `bzImage` pending) |

Full phase-by-phase breakdown, upstream C++ line counts, and completed/remaining items live in [docs/roadmap.md](docs/roadmap.md). Module layout lives in [docs/architecture.md](docs/architecture.md).

### Packages & CLIs

| Package | Role | Verification |
|---|---|---|
| `nix_util` | 80 modules — zero-FFI `libutil` (full inventory in [roadmap](docs/roadmap.md)) | 219 / 219 passing |
| `nix_util_os` | Tier C OS-isolated `libutil` (`11` modules: `file_system_{at,os}`, `file_descriptor_os`, `stream_descriptor`, `linux_{namespaces,processes_os}`, `processes_os`, `signals_os`, `current_process_os`, `users`, `cgroup_os`) | included in suite |
| `nix_store` | Zero-FFI `libstore` crate (`44` modules): paths, NAR/CA, ATerm/`inputMaskDerivation`, protocols, caches | included in suite |
| `nix_store_os` | Tier C store OS layer: live `uds_remote_store`, `flock`, canonicalise/optimise, pure-Blood `bsqlite` DBs | included in suite |
| `nix_expr` | Zero-FFI `libexpr` crate (`23` modules): lexer, arena AST/parser, lazy `thunk_eval` VM, `StringContext` | included in suite |
| `nix_builder` | Sandboxed Linux builder (`build_env`, `sandbox_plan`, `output_scanner`, `local_builder`) | included in suite |
| `nix_fetchers` | Zero-FFI fetchers (`lockfile`, `cache_fetcher`, `nar_bridge`, `castore`) | included in suite |
| `bloody_nix_hash` | Standalone CLI (`file`, `path`, `convert`; zero C FFI) | 13 / 13 vs `nix 2.35.6` |
| `bloody_nix_eval` | Standalone CLI (`--expr`, `--file`, `--json`; zero C FFI, lazy `thunk_eval` VM) | Verified vs `nix eval` (`250/250` diff fuzz) |
| `bloody_nix_store` | Standalone CLI (`ping`, `is-valid`, `path-info`, `query-valid-paths`, `nar-hash`; live daemon RPC) | Exact JSON + NAR hash match vs `nix 2.35.6` |
| `bloody_switch` | Standalone CLI + library (`init-etc`, `rebuild`, `switch`, `boot`, `rollback`, `list-generations`, `gc`) | Verified eval → switch → rollback → gc |
| `bloody_init` | Minimal PID 1 supervisor (`--plan`, `--check`, `--run`; backoff & early mounts) | Verified supervisor + mount plan |

Reference C++ commit: `NixOS/nix` `1e58ec10a440517a3ff81decac8d501f369ac3d6`.

## Quick Start

```sh
nix develop                     # reproducible flake dev shell (or: nix-shell)
./scripts/check.sh              # check, lint, VM + native tests, CLIs, golden/diff suite, docs, audit
./scripts/check.sh --sanitizers # also run --guard, --ubsan, --asan, and VM fuzz lane
./scripts/test_suite.sh --fuzz  # golden, negative-span, tests/lang/, differential vs nix, lib/*.nix, --fuzz
./scripts/release_artifacts.sh  # build release CLIs + SHA256SUMS + CycloneDX 1.5 SBOM into dist/release/
./scripts/build_rootfs.sh --target wsl-x86_64  # reproducible BloodyOS WSL2 tarball -> dist/os/
./tests/os/run.sh               # double-build determinism, parity, chaos switch/gc, chroot self-check
./scripts/cleanup.sh            # preview local artifact/cache cleanup (add --apply [--old-toolchains])
./scripts/bench.sh              # build time, CLI throughput, and peak RSS
blood build bloody_nix_hash.main --release -o dist/bloody-nix-hash
./dist/bloody-nix-hash path --type blake3 --sri ./crates/nix-util
```

### Try BloodyOS on WSL2

Download `bloodyos-wsl-x86_64.tar.gz` directly from [Releases](https://github.com/shanmukha-sai-chinnam/bloody-nix/releases/latest) (no unzip needed), or build it locally with `./scripts/build_rootfs.sh --target wsl-x86_64`:

```powershell
# On Windows (from PowerShell):
wsl --import BloodyOS C:\BloodyOS .\bloodyos-wsl-x86_64.tar.gz
wsl -d BloodyOS
```

Inside BloodyOS:

```sh
cat /etc/hostname
uname -a
bloody-switch list-generations
bloody-switch rebuild --dry-run /share/bloody/os/targets/wsl-x86_64/config.nix
bloody-nix-eval --json --file /share/bloody/os/targets/wsl-x86_64/config.nix
```

To remove it afterward (from PowerShell): `wsl --unregister BloodyOS`.

The WSL2 rootfs tarball (`16M` compressed, bit-for-bit reproducible) self-builds generation 1 via `bloody-switch rebuild` and bundles the 5 BloodyOS control-plane binaries (`bloody-nix-{hash,eval,store}`, `bloody-switch`, `bloody-init`), declarative `/etc` (incl. `fstab`, `nsswitch.conf`, `profile` with `SSL_CERT_FILE`, `generateResolvConf = true`, and `/etc/ssl/certs/ca-bundle.crt`) + `/share/bloody/os/`, static `busybox` `/bin/sh`, `mount` (`util-linux`), GNU `coreutils`, `grep`/`sed`/`awk`/`find`/`xargs`/`tar`/`gzip`, `curl`, `ip`, glibc NSS DNS libs, and required ELF runtime libraries.

`scripts/check.sh` runs `blood check`, `blood lint`, `BLOOD_TEST_VM=1 blood test --release`, `blood test --engine native --release`, builds and smoke-tests the 3 Nix CLIs (`bloody-nix-hash`, `bloody-nix-eval`, `bloody-nix-store`), runs `./scripts/test_suite.sh`, enforces `sync_stats.py --check`, validates `docs/assets/bloody-nix-logo.svg`, and runs `./scripts/coverage_audit.sh`. Run `./tests/os/run.sh` for the BloodyOS rootfs E2E and isolated `unshare -rU chroot` suite.

> On NixOS-WSL (`ld.bfd` binutils `2.46` + `clang 21`), bare `blood test` (`--engine native --dev`) hits a TLS link mismatch in `libblood_std`. Use `./scripts/check.sh` or `--release`.

## Docs

- [Roadmap](docs/roadmap.md) — single source of truth for phase status, C++ inventory, and remaining work
- [Architecture](docs/architecture.md) — directory layout, conventions, and intentional C++ differences
- [Language & Store Specs](spec/syntax.md) — Nix syntax/builtins spec and [store path / NAR / `.drv` rules](spec/store-paths.md)
- [Testing](tests/README.md) — golden, negative-span, differential, fuzz, and sanitizer layers
- [Benchmarks](docs/benchmarks.md) — `BaseNix32`, SHA-256, and NAR performance vs C++/OpenSSL
- [AGENTS.md](AGENTS.md) — porting rules, Blood `0.0.23` gotchas, and `.agents/` skills/hooks

## License

`bloody-nix` is licensed under the [GNU Lesser General Public License v2.1 or later](LICENSE) (`LGPL-2.1-or-later`), matching upstream [NixOS/nix](https://github.com/NixOS/nix) (`1e58ec10a440517a3ff81decac8d501f369ac3d6`). See [SECURITY.md](SECURITY.md) for reporting issues.
