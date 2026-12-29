---
trigger: always_on
---

# Blood Upgrade & Safety Policy

1. **PR-only workflow:**
   - Never push directly to `main`, push tags, or publish releases (`gh release create/upload/edit/delete`).
   - Run Blood toolchain upgrades in a dedicated Git worktree on branch `upgrade/blood-<version>` and open a pull request.
   - Ask the user before merging PRs or publishing releases.

2. **Crypto, hashing, and TLS freeze:**
   - `crates/nix-util/crypto.blood` and `crates/nix-util/hash.blood` already call `std.crypto.*` (`ed25519_*`, `md5`, `sha1`, `sha256`, `sha512`) and `std.hash.Blake3`, which Blood `0.0.26`'s `UPGRADE.md` marks unaudited.
   - Do **not** swap or add crypto, hashing, signature, or TLS code (`pkg/crypto`, `pkg/tls`, `pkg/jwt`, `pkg/bls`, `pkg/kzg`, `pkg/merkle`, `pkg/secp256k1`) without explicit user approval.

3. **Parity & test integrity:**
   - Never weaken, skip, or delete tests to make an upgrade or change pass.
   - Preserve upstream Nix (`2.35.6`) parity.
   - If a Blood compiler or stdlib bug blocks an upgrade, produce a minimal reproduction, draft an upstream issue, keep the pin on the last good version, and stop to report.

4. **Sandbox:**
   - Keep the terminal sandbox enabled (`Auto` or `Request Review`); never switch to the `Turbo` preset.
