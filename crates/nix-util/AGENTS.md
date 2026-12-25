# nix_util

Blood library package (`package.blood` + `.blood` modules) porting `upstream/nix/src/libutil`.

- Run `blood guide` for syntax/laws and `blood guide std` for stdlib signatures.
- Do **not** run bare `blood test` on NixOS-WSL (`--engine native --dev` hits an `ld.bfd` TLS link mismatch). Verify with `../../scripts/check.sh`, `BLOOD_TEST_VM=1 blood test --release`, or `blood test --engine native --release`.
- Follow the root `AGENTS.md` Porting & Parity Checklist and `.agents/skills/port-nix-module/SKILL.md`.
