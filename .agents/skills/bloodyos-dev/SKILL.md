---
name: bloodyos-dev
description: Develops, benchmarks, audits, and verifies vanilla BloodyOS (bloody-switch, bloody-init, bloody-coreutils, daemon_server, rootfs images, and 6/6 double-bootstrap). Use when modifying OS control-plane crates, os/, scripts/build_rootfs.sh, tests/os/run.sh, or chasing OS boot/rebuild speed.
---

# Vanilla BloodyOS Development Workflow

Goal: keep **BloodyOS** minimal, declarative, reproducible, zero-FFI in pure crates, and blazing fast — Linux x86_64 only, `0` runtime `*.nix` end goal (`config.blood` + `bloody.lock`), port only what is needed to boot and operate a base OS.

Key CLIs: `bloody-nix-hash`, `bloody-nix-eval` (`thunk_eval` VM; count in `README.md`), `bloody-nix-store` (`fetch-cache`, `fetch-archive`, `fetch-git`, `build`, `shell`, `daemon`), `bloody-switch` (`rebuild --native|--json`, `init-config`), `bloody-init` (incl. `stage1`), `bloody-coreutils` (`--list-applets` is the SSoT for `build_rootfs.sh` and `tests/os/run.sh`).

## Golden Rules
1. **Measure before optimizing:**
   - Keep `blood build` sequential in `scripts/build_rootfs.sh` (`~7.8s` vs `~45s` shell-parallel due to workspace lock + ThinLTO contention).
   - Pin `--lto thin` across Stage 1 and Stage 2 builds so NixOS and Ubuntu 24.04 produce **6/6 bit-for-bit identical** binaries.
   - Use `--prebuilt-dir` when packaging both `wsl-x86_64` and `qemu-x86_64` images.
2. **Keep pure crates zero C FFI:** `nix_util`, `nix_store`, `nix_expr`, `nix_fetchers`, `bloody_coreutils` must never add raw C `extern` symbols.
3. **Never swallow errors or use `LIKE` wildcards on store paths:**
   - Validate Nix32 hash parts via `nix_util.base_nix32.lookup_reverse` and query SQLite with range scans (`>= ?1 LIMIT 1`), matching `upstream/nix/src/libstore/local-store.cc`.
   - Use explicit `Option` / typed `catch` arms (no `empty_catch_swallow` or `silent_catch`).
4. **Portability & streaming rules:**
   - Canonicalize caller paths in shell scripts before `cd "$ROOT_DIR"`, and use here-strings (`<<< "$VAR"`) instead of `printf | grep -q` under `set -euo pipefail` to avoid SIGPIPE 141.
   - In test derivation `/bin/sh -c` scripts, export `PATH` explicitly (`build_env` resets `PATH=/path-not-set`, which breaks Ubuntu `dash`).
   - Never buffer unbounded stdin to EOF in streaming filters like `head`; read chunks with `std.sys.Stdio.read_in_max` and stop early.
   - Use `--prebuilt-dir` in CI and local E2E loops to avoid redundant 6-binary `--lto thin` builds.

## Fast Verification Loop
```sh
./scripts/check.sh --fast        # ~10s: check, lint, VM release tests
./tests/os/run.sh                # determinism, symlink/mode audit, eval parity, chaos gc, ctl-socket, chroot
./scripts/bootstrap_check.sh     # Stage 1 -> Stage 2 double-bootstrap (6/6 bit-for-bit SHA-256)
./scripts/check.sh --sanitizers  # before finishing a milestone
```

## Sync & Hygiene Before Pushing
```sh
python3 -B ./scripts/sync_stats.py --check
actionlint .github/workflows/*.yml
./scripts/coverage_audit.sh
./scripts/cleanup.sh --dry-run   # apply when local /tmp/bnix-* or dist/ piles up
```
Skip CI on docs-only commits with `[skip ci]`.
