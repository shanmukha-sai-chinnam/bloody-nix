# Blood Upgrade & Safety Rules

- **PR-only workflow.** Never push directly to `main`, push tags, or publish releases without explicit user approval. Run Blood upgrades in a dedicated Git worktree on `upgrade/blood-<version>`.
- **Crypto & TLS freeze.** Do not add or swap `std.crypto`, `pkg/crypto`, `pkg/tls`, `pkg/jwt`, `pkg/bls`, `pkg/kzg`, `pkg/merkle`, or `pkg/secp256k1` without explicit user approval (marked unaudited by pre-1.0 Blood).
- **Test integrity & parity.** Never weaken, skip, or delete tests. On Blood compiler/stdlib bugs, produce a minimal reproduction, draft an upstream issue, and hold the pin on the last good version.
- **Sandbox.** Keep the terminal sandbox enabled (`Auto` or `Request Review`); never use `Turbo`.
