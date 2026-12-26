# Store Paths, Hashing & Serialization Specification (`bloody-nix`)

Reference specification for store path rules, content addressing, NAR serialization, ATerm derivations, and `.narinfo` metadata implemented in [`crates/nix-util/`](../crates/nix-util/) and [`crates/nix-store/`](../crates/nix-store/). Verified against `NixOS/nix` `2.35.6` (`1e58ec10a440517a3ff81decac8d501f369ac3d6`).

## 1. Store Path Basename (`crates/nix-store/store_path.blood`)

Format: `<hash>-<name>` (default store directory `/nix/store`).

- **`<hash>`:** Exactly `32` lowercase Nix32 characters (`0-9`, `a-z` omitting `e`, `o`, `u`, `t`), encoding a 160-bit compressed hash.
- **Separator:** Literal `-` at byte offset `32`.
- **`<name>` (`check_name`):**
  - Non-empty, maximum `211` bytes (`MAX_BASENAME_LEN = 244`).
  - Allowed bytes: `0-9`, `a-z`, `A-Z`, `+`, `-`, `.`, `_`, `?`, `=`.
  - First dash-separated component must not be `.` or `..` (rejects `.`, `..`, `.-foo`, `..-foo`).
- **Derivations:** Basenames ending in `.drv` (`DRV_EXTENSION`).
- **Dummy path:** `ffffffffffffffffffffffffffffffff-x`.

## 2. Store Path Hashing (`crates/nix-store/store_dir_config.blood`)

- **Text / `make_store_path`:**
  1. Construct descriptor string: `<type>:sha256:<hex-sha256>:/nix/store:<name>`.
  2. Hash descriptor with SHA-256.
  3. Compress digest from 32 bytes to 20 bytes by XOR-folding: `out[i % 20] ^= in[i]`.
  4. Encode 20 bytes with Nix32 (`32` chars) and append `-<name>`.
- **Example verified vs `nix eval --raw --expr 'builtins.toFile "hello.txt" "hello"'`:**
  `/nix/store/q790zdjk75hm2cn42nh77pqw4gbv1b88-hello.txt`

## 3. Content Addressing (`crates/nix-store/content_address.blood`)

- Methods: `Flat`, `Nar` (`nix-archive`), `Text`.
- Supported hash algorithms: `MD5`, `SHA1`, `SHA256`, `SHA512`, `BLAKE3`.
- Wire formats: `<method>:<algo>:<digest>` (e.g. `nar:sha256-...`), checked for self-reference validity (`SelfRefInText`).

## 4. NAR Serialization (`crates/nix-util/nar.blood`, `fs_nar.blood`)

- Little-endian `u64` length-prefixed byte strings padded with `0x00` bytes to 8-byte boundaries.
- Archive header: `nix-archive-1`.
- Node forms:
  - Regular file: `( type regular [executable ""] contents <bytes> )`
  - Directory: `( type directory ( entry ( name <sorted-name> node <node> ) )* )`
  - Symlink: `( type symlink target <target> )`
- Decoders reject non-zero padding bytes, unsorted/duplicate directory entries, illegal names, and trailing garbage bytes after the closing `)`.

## 5. Derivation ATerm Format (`crates/nix-store/derivations.blood`)

```text
Derive([outputs],[inputDrvs],[inputSrcs],"platform","builder",[args],[env])
```

- `outputs`, `inputDrvs`, `inputSrcs`, and `env` keys must be strictly sorted.
- String escapes allow `\n`, `\r`, `\t`, `\\`, `\"`; invalid escapes fail with `DerivationError.Format`.
- Trailing bytes after the closing `)` are rejected.
- Derivation store path hashes the input-masked ATerm (`sha256` compressed to 20 bytes in Nix32); `Derivation.unparse_masked` substitutes transitive `input_drvs` with their input-masked SHA-256 digests (`inputMaskDerivation`).
- Supports multi-output `outputs = [ "out" "dev" ]`, `builtins.derivationStrict`, and `__structuredAttrs = true` (`__json` env serialization).
- **Example verified vs `nix 2.35.6`:** [`tests/store/bloody-test.drv`](../tests/store/bloody-test.drv) → `/nix/store/4cc4b40kmlcb550hrw60ccwsq1n6fmgy-bloody-test.drv`.

## 6. `.narinfo` & Ed25519 Signatures (`crates/nix-store/nar_info.blood`, `path_info.blood`)

- Line-oriented `Key: Value` format (`StorePath`, `URL`, `Compression`, `FileHash`, `FileSize`, `NarHash`, `NarSize`, `References`, `Deriver`, `Sig`, `CA`).
- Empty `Compression:` defaults to `bzip2`; `Deriver: unknown-deriver` maps to `None`.
- Required fields include `StorePath`, `URL`, `NarHash`, `NarSize`.
- Ed25519 fingerprint format: `1;<store-path>;<nar-hash-sri-or-nix32>;<nar-size>;<comma-refs>`.
