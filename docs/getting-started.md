# Getting Started

Complete setup, build, and boot guide for `bloody-nix` and **BloodyOS**.

## Install Standalone (Linux x86_64)

No C++ `nix` or `nixpkgs` required — installs the 6 standalone binaries into `~/.local/bin` after verifying `SHA256SUMS`:

```sh
curl -fsSL https://raw.githubusercontent.com/shanmukha-sai-chinnam/bloody-nix/main/scripts/install.sh | sh
# Or from a local release directory built with ./scripts/release_artifacts.sh:
./scripts/install.sh --local-dir dist/release --prefix "$HOME/.local"
```

## Ephemeral Shells (`bloody-nix-store shell`)

Realize one or more `.nix` or `.drv` derivations, prepend their `bin/` directories to `PATH`, and launch `--command` (or an interactive shell):

```sh
bloody-nix-store shell [--store DIR] [--db PATH] [--no-sandbox] [--pure] [--dry-run] [--keep VAR]... [--command CMD] <file.nix|file.drv>...
```

Example:

```sh
bloody-nix-store shell --pure --keep HOME --command "my-tool --version" ./tool.nix
```

## Dev Environment

```sh
nix develop                       # reproducible flake shell (or: nix-shell)
./scripts/check.sh                # check, lint, VM + native tests, CLIs, golden/diff suite, docs, audit
./scripts/check.sh --sanitizers   # also run --guard, --ubsan, --asan, and VM fuzz lane
./scripts/test_suite.sh --fuzz    # golden, negative-span, tests/lang/, diff vs nix, lib/*.nix, --fuzz
./scripts/release_artifacts.sh    # release CLIs + SHA256SUMS + CycloneDX 1.5 SBOM -> dist/release/
./scripts/cleanup.sh              # preview local artifact/cache cleanup (add --apply [--old-toolchains])
./scripts/bench.sh                # build time, CLI throughput, and peak RSS
actionlint .github/workflows/*.yml # validate GitHub Actions YAML locally
act -j verify -P ubuntu-latest=catthehacker/ubuntu:act-latest  # run verify CI job locally (requires Docker)
```

> On NixOS-WSL (`ld.bfd` binutils `2.46` + `clang 23.1.7`), bare `blood test` (`--engine native --dev`) hits a TLS link mismatch in `libblood_std`. Use `./scripts/check.sh` or `--release`.

### Standalone CLI Example

```sh
blood build bloody_nix_hash.main --release -o dist/bloody-nix-hash
./dist/bloody-nix-hash path --type blake3 --sri ./crates/nix-util
```

## Packages & CLIs

| Package | Role | Verification |
|---|---|---|
| `nix_util` | 86 modules — zero-FFI `libutil` (full inventory in [roadmap](roadmap.md)) | 239 / 239 passing |
| `nix_util_os` | Tier C OS-isolated `libutil` (`12` modules) | included in suite |
| `nix_store` | Zero-FFI `libstore` crate (`44` modules): paths, NAR/CA, ATerm, protocols, caches | included in suite |
| `nix_store_os` | Tier C store OS layer: live `uds_remote_store`, `flock`, pure-Blood `bsqlite` DBs | included in suite |
| `nix_expr` | Zero-FFI `libexpr` crate (`24` modules): lexer, parser, lazy `thunk_eval` VM, `StringContext` | included in suite |
| `nix_builder` | Sandboxed Linux builder (`build_env`, `sandbox_plan`, `output_scanner`, `local_builder`) | included in suite |
| `nix_fetchers` | Fetchers (`lockfile`, `cache_fetcher`, `archive_fetcher`, `git_fetcher`, `nar_bridge`, `castore`) | included in suite |
| `bloody_nix_hash` | Standalone CLI (`file`, `path`, `convert`; zero C FFI) | 13 / 13 vs `nix 2.35.6` |
| `bloody_nix_eval` | Standalone CLI (`--expr`, `--file`, `--json`; zero C FFI) | `300/300` diff fuzz vs `nix eval` |
| `bloody_nix_store` | Standalone CLI (`ping`, `is-valid`, `path-info`, `query-valid-paths`, `nar-hash`, `fetch-cache`, `fetch-archive`, `fetch-git`, `build`, `shell`, `daemon`) | Exact match vs `nix 2.35.6` + Blood daemon, fetchers, DAG `build` & `shell` |
| `bloody_switch` | Declarative OS manager (`init-etc`, `init-config`, `rebuild [--native\|--json]`, `diff`, `switch`, `boot`, `rollback`, `list-generations`, `gc`) | Live WSL2 eval → switch → rollback + pure-Blood `config.blood`/`bloody.lock` |
| `bloody_init` | Minimal PID 1 supervisor (`--boot`, `--plan`, `--check`, `--run`, `--ctl-serve`, `--ctl-ping`, `--ctl-reload`) | Verified in WSL2, QEMU Linux `6.18.68` & live ctl socket |
| `bloody_coreutils` | Zero-FFI Blood-native coreutils (61 commands: `echo`, `true`, `false`, `pwd`, `cat`, `ls`, `mkdir`, `rmdir`, `rm`, `cp`, `mv`, `ln`, `chmod`, `touch`, `stat`, `basename`, `dirname`, `head`, `tail`, `wc`, `sha256sum`, `readlink`, `realpath`, `grep`, `printenv`, `env`, `which`, `hostname`, `uname`, `id`, `sort`, `uniq`, `seq`, `cut`, `tee`, `tr`, `yes`, `tar`, `gzip`, `gunzip`, `zcat`, `bzip2`, `bunzip2`, `bzcat`, `xz`, `unxz`, `xzcat`, `zstd`, `unzstd`, `zstdcat`, `diff`, `cmp`, `patch`, `find`, `sed`, `xargs`, `free`, `ps`, `jq`, `awk`, `less`) | Unit + `111/111` GNU diff + isolated chroot verified |

Reference C++ commit: `NixOS/nix` `1e58ec10a440517a3ff81decac8d501f369ac3d6`.

## BloodyOS on WSL2

Download `bloodyos-wsl-x86_64.tar.gz` from [Releases](https://github.com/shanmukha-sai-chinnam/bloody-nix/releases/latest) (no unzip needed), or build it locally:

```sh
./scripts/build_rootfs.sh --target wsl-x86_64   # -> dist/os/bloodyos-wsl-x86_64.tar.gz
./tests/os/run.sh                               # determinism, parity, chaos switch/gc, chroot suite
./scripts/bootstrap_check.sh                    # Self-hosting check: rebuild all 6 binaries inside BloodyOS and verify identical SHA-256 checksums
```

The base tarball (`24 MB`, reproducible) self-builds generation 1 via `bloody-switch rebuild` and bundles all 6 Blood binaries (incl. `61` `bloody-coreutils` applets), declarative `/etc` (12 files incl. `services.tsv`, `fstab`, `nsswitch.conf`, `profile` with `SSL_CERT_FILE`, `generateResolvConf = true`, CA bundle), `/share/bloody/os/`, static `busybox` `/bin/sh`, `mount`, GNU `coreutils`, `nano`, `curl`, `ip`, `ssh`, `openssl`, glibc NSS DNS libs, and runtime ELF libs. For headless dev servers (such as Antigravity), build `--target wsl-x86_64-dev` (`154 MB`, adds `bash`, `git`, `node`, `python3`, `/usr/bin/env`, `/mnt/c`, and glibc FHS loader links).

### Import & Verify Base `BloodyOS` (Windows PowerShell)

Download to `$HOME\Downloads` (avoids `curl: (23)` write errors if PowerShell starts in `C:\WINDOWS\System32`):

```powershell
curl.exe -fsSL -o "$HOME\Downloads\bloodyos-wsl-x86_64.tar.gz" `
  https://github.com/shanmukha-sai-chinnam/bloody-nix/releases/latest/download/bloodyos-wsl-x86_64.tar.gz
wsl --import BloodyOS C:\BloodyOS "$HOME\Downloads\bloodyos-wsl-x86_64.tar.gz"
wsl -d BloodyOS
```

### Build & Import `BloodyOS-Dev` (WSL2 dev image for Antigravity)

`bloodyos-wsl-x86_64-dev.tar.gz` is built locally (not published in Releases) so the base tarball stays `24 MB`.

```sh
# 1. In NixOS-WSL (rebuild after upgrading bloody-nix):
nix develop --command ./scripts/build_rootfs.sh --target wsl-x86_64-dev --out dist/os
```

```powershell
# 2. In Windows PowerShell (unregister first when replacing an older import):
wsl --unregister BloodyOS-Dev   # only if already imported
wsl --import BloodyOS-Dev C:\BloodyOS-Dev \\wsl.localhost\NixOS\home\<user>\bnix\dist\os\bloodyos-wsl-x86_64-dev.tar.gz
wsl -d BloodyOS-Dev
```

### Smoke Test Inside BloodyOS / BloodyOS-Dev

Declarative OS files live under `/etc/` (and `/share/bloody/os/`). `bloody-coreutils` uses `--version` or `-V` (not `-v`).

```sh
. /etc/profile
bloody-coreutils --version
bloody-coreutils --list-applets | wc -w          # expect: 61
printf 'a:10\nb:20\n' | awk -F: '{ s += $2 } END { print s }'
printf 'hello\n' | bzip2 -c | bzcat
printf 'one\ntwo\n' | less -N
free -h && ps -e | head -n 5
printf '{"ok":true}\n' | jq -r '.ok'

bloody-switch list-generations
bloody-switch rebuild --store /tmp/s --profile /tmp/p/system --current /tmp/cur --etc /tmp/etc --native wsl-x86_64
curl -fsSI https://github.com | head -n 3

# Live declarative config mutation & rollback (isolated in /tmp)
bloody-switch rebuild --store /tmp/s --profile /tmp/p/system --current /tmp/cur --etc /tmp/etc --native wsl-x86_64 --hostname bloodyos-v2
bloody-switch rollback --profile /tmp/p/system --current /tmp/cur --etc /tmp/etc
rm -rf /tmp/s /tmp/p /tmp/cur /tmp/etc
```

On `BloodyOS-Dev`, also confirm the dev closure: `bash --version && git --version && node --version && python3 --version && ls -ld /mnt/c /lib64/ld-linux-x86-64.so.2`.

Remove afterward (from PowerShell): `wsl --unregister BloodyOS` (or `wsl --unregister BloodyOS-Dev`).

## BloodyOS on QEMU

Build the initramfs (requires `cpio`) and boot with any Linux x86_64 `bzImage`:

```sh
./scripts/build_rootfs.sh --target qemu-x86_64
qemu-system-x86_64 \
  -kernel /path/to/bzImage \
  -initrd dist/os/bloodyos-initramfs.cpio.gz \
  -machine q35 -cpu max -m 1024 -nographic -serial mon:stdio \
  -nic user,model=virtio-net-pci \
  -append "console=ttyS0 rdinit=/sbin/bloody-stage1"
```

`-cpu max` is required because Blood `--release` emits AVX instructions. `/sbin/bloody-stage1` mounts `devtmpfs`, `proc`, `sysfs`, and `tmpfs` on `/run` and `/tmp`, runs `/sbin/bloody-init --boot` (`control-plane: with exit code 0 -> ServiceState.Stopped`), and opens a root `ash` shell (`~3s` on Linux `6.18.68`).
