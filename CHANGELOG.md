# Changelog

Notable changes to `bloody-nix` and **BloodyOS**.

## [v0.3.0] - 2026-12-29

- **Upgraded toolchain to Blood `0.0.26`:** updated `bsqlite` lockfile, fixed 3 `v0.0.26` borrow/exhaustiveness checks (`http_binary_cache_store.blood`, `error.blood`, `pool.blood`), and verified `410/410` across VM, native, `--guard`, `--ubsan`, and `--asan` plus `7/7` VM fuzz.
- **Double-bootstrap self-hosting (Phase G complete):** `scripts/bootstrap_check.sh` rebuilds all 5 BloodyOS binaries inside an isolated Stage 1 BloodyOS chroot and matches **5/5 SHA-256s bit-for-bit**.
- **Working BloodyOS userland (Phase H.1, `18M` reproducible tarball):** bundled `xz`, `zstd`, `bzip2`, `diff`, `cmp`, `patch`, `less`, `which`, `ps`, `free`, `jq`, `nano`, `ssh`, and `openssl` (all verified inside `unshare -rU chroot` + QEMU Linux `6.18.68`).
- **Signed binary-cache pull CLI (Phase H.2):** added `bloody-nix-store fetch-cache` reusing zero-FFI `nix_fetchers.cache_fetcher` + `nix_store.named_key`.

## [v0.2.0] - 2026-12-26

- **QEMU Linux `6.18.68` boot verified:** added `/sbin/bloody-stage1` (mounts `devtmpfs`/`proc`/`sysfs`/`tmpfs`), `--boot`/0-arg PID 1 path in `bloody-init`, `-cpu max` in `qemu.args` (`blood` `--release` emits AVX), and `scripts/test_qemu.sh` (`2.97s` to `# ` shell).
- **Re-enabled `qemu-x86_64` release assets** alongside `wsl-x86_64` and standalone CLIs (`11` assets total).
- **Docs & CI:** streamlined `README.md`, added `docs/getting-started.md`, updated `docs/benchmarks.md` with Blood `0.0.23` vs `nix 2.35.6` CLI numbers (`eval` 25.9×, `hash path` 27.0×, `store ping` 5.9× faster) and build/RSS rows for all 5 binaries, and added `paths-ignore` for docs-only CI skips.

## [v0.1.2] - 2026-12-26

- **On-host declarative `bloody-switch rebuild`:** evaluates `os/targets/wsl-x86_64/config.nix` directly via `nix_expr.thunk_eval` (zero subprocesses) into Nix32-hashed store paths; rootfs generation 1 is now self-built.
- **Networking & HTTPS in WSL2:** bundled `curl`, `ip`, TLS CA bundle (`/etc/ssl/certs/ca-bundle.crt` + `SSL_CERT_FILE`), and glibc NSS DNS libs (`libnss_dns.so.2`, `libnss_files.so.2`, `libresolv.so.2`). Verified live `HTTP/2 200` and config-mutation `rebuild -> rollback`.
- **Release safety:** `release.yml` no longer `--clobber`s pre-verified release assets.

## [v0.1.1] - 2026-12-26

- **WSL2 userland:** added `generateResolvConf = true`, `/etc/nsswitch.conf`, `/etc/profile`, and bundled `grep`, `sed`, `awk`, `find`, `xargs`, `tar`, and `gzip`.
- **Fixed relative `--out` bug** in `scripts/build_rootfs.sh` (`bloodyos-initramfs.cpio.gz`).
- **Scoped releases** to E2E-verified artifacts (pruned untested QEMU assets until verified in `v0.2.0`).

## [v0.1.0] - 2026-12-26

- First public preview release of `bloody-nix` (`174` modules, `405/405` tests, `78` builtins) and bootable **BloodyOS WSL2** rootfs (`bloodyos-wsl-x86_64.tar.gz` with runtime ELF libs, static `busybox` `/bin/sh`, `mount`, GNU `coreutils`, `/etc/fstab`, `mountFsTab = false`, `/mnt`, and `1777` `/tmp`).
- Removed GitHub Pages site/workflow/deployment history while keeping the README logo (`docs/assets/bloody-nix-logo.jpg`).
