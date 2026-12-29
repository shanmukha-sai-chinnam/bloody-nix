#!/usr/bin/env python3
"""Stop hook for bloody-nix: prevents ending a turn with drifted docs/stats/tree/CLIs,
coverage/smell/duplication failures, or unverified Blood/lockfile/toolchain-pin changes.
Respects continuationActive to avoid infinite loops.
"""
import json
import os
import subprocess
import sys


def main():
    try:
        payload = json.load(sys.stdin)
    except Exception:
        sys.stdout.write("{}")
        return

    if payload.get("continuationActive"):
        sys.stdout.write("{}")
        return
    if payload.get("fullyIdle") is False:
        sys.stdout.write("{}")
        return
    if payload.get("terminationReason") != "NO_TOOL_CALL":
        sys.stdout.write("{}")
        return

    paths = payload.get("workspacePaths") or []
    root = paths[0] if paths else os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

    # Only gate when working tree has uncommitted changes.
    try:
        st = subprocess.check_output(
            ["git", "status", "--porcelain"],
            cwd=root,
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=3,
        ).strip()
    except Exception:
        sys.stdout.write("{}")
        return
    if not st:
        sys.stdout.write("{}")
        return

    norm_root = root.replace("\\", "/").rstrip("/")
    in_subagent_wt = "subagent-" in os.path.basename(norm_root) or "/worktrees/" in norm_root

    checks = []
    sync_script = os.path.join(root, "scripts", "sync_stats.py")
    if (not in_subagent_wt) and os.path.isfile(sync_script):
        checks.append((["python3", "-B", sync_script, "--check"], "sync_stats drift"))
    audit_script = os.path.join(root, "scripts", "coverage_audit.sh")
    if os.path.isfile(audit_script):
        checks.append((["bash", audit_script], "coverage/duplication audit"))
    verify_script = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "scripts", "verify_stamp.py"))
    if (not in_subagent_wt) and os.path.isfile(verify_script):
        checks.append((
            ["python3", "-B", verify_script, "check", root],
            "unverified Blood/pin changes — run `./scripts/check.sh`",
        ))

    for argv, label in checks:
        try:
            res = subprocess.run(argv, cwd=root, capture_output=True, text=True, timeout=4)
        except Exception:
            continue
        if res.returncode != 0:
            detail = (res.stderr or res.stdout).strip().replace("\n", " | ")[:400]
            sys.stdout.write(json.dumps({
                "decision": "continue",
                "reason": f"bloody-nix stop gate failed ({label}): {detail}. Fix before finishing.",
            }))
            return

    sys.stdout.write("{}")


if __name__ == "__main__":
    main()
