"""Dynamic Workflow (/run-workflow) script for upgrading bloody-nix to a new
anomalyco/blood release in an isolated Git worktree.

Invoke with:
  run_workflow(
      ScriptPath="/home/damathryxx64/bnix/.agents/skills/blood-upgrade/scripts/blood_upgrade_workflow.py",
      Description="Upgrade bloody-nix to Blood <target_version>",
      Args={
          "base_version": "<current_pin>",
          "target_version": "<target_version>",
          "worktree_path": "/home/damathryxx64/bnix-upgrade-<target_version>",
          "crates": [],           # optional explicit override; empty uses reader output
          "max_tokens": 1200000,  # includes cache_read_tokens
          "max_seconds": 3600,
      },
  )
"""

base_version = args.get("base_version", "")
target_version = args.get("target_version", "")
worktree_path = args.get("worktree_path", "")
explicit_crates = list(args.get("crates") or [])
max_tokens = int(args.get("max_tokens", 1_200_000))
max_seconds = int(args.get("max_seconds", 3600))

if not base_version or not target_version or not worktree_path:
    raise ValueError("Args must include base_version, target_version, and worktree_path")

RELEASE_SCHEMA = {
    "type": "object",
    "properties": {
        "breaking_changes": {"type": "array", "items": {"type": "string"}},
        "silent_traps": {"type": "array", "items": {"type": "string"}},
        "rewrite_passes": {"type": "array", "items": {"type": "string"}},
        "feature_candidates": {"type": "array", "items": {"type": "string"}},
        "unaudited_warnings": {"type": "array", "items": {"type": "string"}},
        "affected_crates": {"type": "array", "items": {"type": "string"}},
    },
    "required": [
        "breaking_changes",
        "silent_traps",
        "rewrite_passes",
        "feature_candidates",
        "unaudited_warnings",
        "affected_crates",
    ],
}

MIGRATE_SCHEMA = {
    "type": "object",
    "properties": {
        "crate": {"type": "string"},
        "status": {"type": "string", "enum": ["migrated", "no_changes", "blocked_compiler_bug", "failed"]},
        "files_edited": {"type": "array", "items": {"type": "string"}},
        "checks_run": {"type": "array", "items": {"type": "string"}},
        "notes": {"type": "string"},
    },
    "required": ["crate", "status", "files_edited", "checks_run", "notes"],
}

VERIFY_SCHEMA = {
    "type": "object",
    "properties": {
        "passed": {"type": "boolean"},
        "check_sh_sanitizers": {"type": "string"},
        "bootstrap_check": {"type": "string"},
        "qemu_smoke": {"type": "string"},
        "coverage_and_stats": {"type": "string"},
        "failures": {"type": "array", "items": {"type": "string"}},
    },
    "required": [
        "passed",
        "check_sh_sanitizers",
        "bootstrap_check",
        "qemu_smoke",
        "coverage_and_stats",
        "failures",
    ],
}

REVIEW_SCHEMA = {
    "type": "object",
    "properties": {
        "verdict": {"type": "string", "enum": ["APPROVE", "CHANGES_REQUESTED"]},
        "weakened_tests": {"type": "array", "items": {"type": "string"}},
        "crypto_tls_changes": {"type": "array", "items": {"type": "string"}},
        "findings": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["verdict", "weakened_tests", "crypto_tls_changes", "findings"],
}


async def run_upgrade(scope):
    phase("Read release notes")
    notes = await agent(
        (
            f"Read every anomalyco/blood release note between {base_version} and {target_version}, "
            f"plus ~/.blood/toolchains/{target_version}/share/migrations/UPGRADE.md and "
            f"~/.blood/toolchains/{target_version}/share/migrations/api-diff.txt. "
            f"Scan {worktree_path}/crates/* for affected symbols and return structured findings. "
            "Do not edit any files. Flag all unaudited crypto/TLS warnings."
        ),
        schema=RELEASE_SCHEMA,
        role=f"Read Blood {base_version}->{target_version} notes",
        type_name="release-notes-reader",
    )
    log(
        f"Notes summary: {len(notes['breaking_changes'])} breaking, "
        f"{len(notes['silent_traps'])} silent traps, "
        f"{len(notes['unaudited_warnings'])} unaudited warnings"
    )

    crates = explicit_crates if explicit_crates else notes["affected_crates"]
    phase("Migrate affected crates")
    if not crates:
        migrations = []
        log("No affected crates reported; skipping parallel migration fan-out.")
    else:
        log(f"Migrating {len(crates)} crate(s): {', '.join(crates)}")
        migrations = await parallel(
            crates,
            lambda crate: agent(
                (
                    f"In worktree {worktree_path}, migrate ONLY `{crate}` from Blood {base_version} "
                    f"to {target_version}. Breaking changes: {notes['breaking_changes']}. "
                    f"Silent traps: {notes['silent_traps']}. "
                    "Never weaken/delete tests, never swap crypto/TLS libs, and never run bare `blood test` "
                    "or `--engine native --dev`. Run `blood check` and VM release tests for this crate. "
                    "If blocked by a Blood compiler/stdlib bug, stop and return status='blocked_compiler_bug' "
                    "with a minimal repro in `notes`."
                ),
                schema=MIGRATE_SCHEMA,
                role=f"Migrate {crate}",
                type_name="package-migrator",
            ),
        )
        for m in migrations:
            log(f"  {m['crate']}: {m['status']} ({len(m['files_edited'])} file(s))")

    phase("Verify and review")
    verify_task = agent(
        (
            f"Read-only verification of worktree {worktree_path} for Blood {target_version}. "
            "Run `./scripts/check.sh --sanitizers`, `./scripts/bootstrap_check.sh`, "
            "`./scripts/test_qemu.sh` (report clearly if kernel/QEMU is unavailable), "
            "`./scripts/coverage_audit.sh`, and `python3 -B ./scripts/sync_stats.py --check`. "
            "Do not edit any files. Return exact observed results."
        ),
        schema=VERIFY_SCHEMA,
        role=f"Verify Blood {target_version}",
        type_name="upgrade-verifier",
    )
    review_task = agent(
        (
            f"Read-only audit of `git -C {worktree_path} diff main...HEAD` (and unstaged diff) "
            f"for the Blood {base_version}->{target_version} upgrade. Flag weakened/deleted tests, "
            "any new or swapped std.crypto/pkg/crypto/pkg/tls/pkg/jwt usage, silent pattern traps, "
            "pin mismatches, duplicate helpers, and doc drift. Do not edit any files."
        ),
        schema=REVIEW_SCHEMA,
        role=f"Review Blood {target_version} diff",
        type_name="upgrade-reviewer",
    )
    verification, review = await parallel(
        [verify_task, review_task],
        lambda task: task,
    )
    log(f"Verify passed={verification['passed']} failures={len(verification['failures'])}")
    log(f"Review verdict={review['verdict']} findings={len(review['findings'])}")
    log(f"Total tokens used: {tokens_used(scope)['total_tokens']}")

    return {
        "base_version": base_version,
        "target_version": target_version,
        "worktree_path": worktree_path,
        "notes": notes,
        "migrations": migrations,
        "verification": verification,
        "review": review,
    }


try:
    result = await with_budget(
        run_upgrade,
        max_tokens=max_tokens,
        max_agents=max(4, len(explicit_crates) + 4) if explicit_crates else 18,
        max_seconds=max_seconds,
    )
except BudgetExceeded as exc:
    log(f"stopped by budget: {exc}")
    raise

result
