# Security Policy

## Project Status

`bloody-nix` is an incremental port of [NixOS/nix](https://github.com/NixOS/nix) (`1e58ec10a440517a3ff81decac8d501f369ac3d6`) to [Blood](https://github.com/anomalyco/blood). It currently implements `nix_util` (`83` modules), `nix_util_os`, `nix_store`, `nix_store_os`, `nix_expr`, `nix_builder`, and `nix_fetchers` across 7 crates and 3 standalone CLIs (`bloody-nix-hash`, `bloody-nix-eval`, `bloody-nix-store`), plus the BloodyOS control-plane tools (`bloody-switch`, `bloody-init`, `bloody-coreutils`). It is not yet a production replacement for the Nix daemon or evaluator.

## Reporting a Vulnerability

Please report security issues (path traversal, archive extraction bugs, hash/crypto discrepancies, integer/slice panics, or sanitizer findings) privately via **GitHub Security Advisories** on this repository, or open a minimal non-exploitable issue at <https://github.com/shanmukha-sai-chinnam/bloody-nix/issues> if no advisory channel is available.

Include:
- Commit SHA and Blood toolchain version (`blood --version`)
- Minimal reproducing input or test case
- Expected behavior (e.g., `nix 2.35.6` / RFC output) vs observed output
