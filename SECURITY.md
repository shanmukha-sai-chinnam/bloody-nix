# Security Policy

## Project Status

`bloody-nix` is an incremental port of [NixOS/nix](https://github.com/NixOS/nix) (`1e58ec10a440517a3ff81decac8d501f369ac3d6`) to [Blood](https://github.com/anomalyco/blood). It currently implements `nix_util` (`86` modules), `nix_util_os`, `nix_store`, `nix_store_os`, `nix_expr`, `nix_builder`, and `nix_fetchers` across 7 crates and 3 standalone CLIs (`bloody-nix-hash`, `bloody-nix-eval`, `bloody-nix-store`), plus the BloodyOS control-plane tools (`bloody-switch`, `bloody-init`, `bloody-coreutils`). It is not yet a production replacement for the Nix daemon or evaluator.

## Reporting a Vulnerability

Please report security issues (path traversal, archive extraction bugs, hash/crypto discrepancies, integer/slice panics, or sanitizer findings) privately via **GitHub Security Advisories** on this repository, or open a minimal non-exploitable issue at <https://github.com/shanmukha-sai-chinnam/bloody-nix/issues> if no advisory channel is available.

Include:
- Commit SHA and Blood toolchain version (`blood --version`)
- Minimal reproducing input or test case
- Expected behavior (e.g., `nix 2.35.6` / RFC output) vs observed output

## Unaudited Cryptography & TLS Surface

Upstream Blood (`.github/SECURITY.md`) marks pure-Blood `std.crypto.*`, `std.hash.Blake3`, and `*.Unaudited` unaudited (tracking roadmap: `anomalyco/blood#10317`). In `bloody-nix`, those primitives are currently used in exactly three modules:

- `crates/nix-util/crypto.blood` — `std.crypto.ed25519_{verify_bytes,public,keygen,sign_bytes}`
- `crates/nix-util/hash.blood` — `std.crypto.{md5,sha1,sha256,sha512}` and `std.hash.Blake3`
- `crates/nix-store/named_key.blood` — `std.crypto.ed25519_{verify_bytes,public,sign_bytes}`

No `pkg/{crypto,tls,jwt,bls,kzg,merkle,secp256k1}` packages are imported. Adding or swapping crypto/TLS backends (including upstream's AWS-LC `crypto.awslc` / `tls.awslc` bindings, `anomalyco/blood#12067`) is frozen until explicitly approved.

Runtime TLS/network boundaries in BloodyOS remain delegated to system `curl`, `openssl`, and `ssh`.
