#!/usr/bin/env python3
"""PreToolUse hook for bloody-nix: blocks broken native --dev blood test links
on NixOS-WSL and asks confirmation before destructive git/upstream commands.
"""
import json
import os
import re
import subprocess
import sys

def emit(obj):
    sys.stdout.write(json.dumps(obj))

def main():
    try:
        payload = json.load(sys.stdin)
    except Exception:
        emit({"decision": "allow"})
        return

    tool_call = payload.get("toolCall") or {}
    if tool_call.get("name") != "run_command":
        emit({"decision": "allow"})
        return

    cmd = str((tool_call.get("args") or {}).get("CommandLine") or "")

    # Block bare `blood test` or explicit `--engine native --dev` (ld.bfd TLS mismatch on NixOS-WSL).
    if re.search(r"\bblood\s+test\b", cmd):
        if re.search(r"--dev\b", cmd) and re.search(r"--engine\s+native\b", cmd):
            emit({
                "decision": "deny",
                "reason": "blood test --engine native --dev fails linking on NixOS-WSL (ld.bfd binutils 2.46 + clang 21 TLS mismatch). Use ./scripts/check.sh, BLOOD_TEST_VM=1 blood test --release, or blood test --engine native --release.",
            })
            return
        safe = (
            re.search(r"--release\b", cmd)
            or re.search(r"--engine\s+vm\b", cmd)
            or re.search(r"--help\b|-h\b|--list\b", cmd)
            or re.search(r"\bBLOOD_TEST_VM=1\b", cmd)
        )
        if not safe:
            emit({
                "decision": "deny",
                "reason": "Bare `blood test` defaults to --engine native --dev, which fails linking on NixOS-WSL. Use ./scripts/check.sh, BLOOD_TEST_VM=1 blood test --release, or blood test --engine native --release.",
            })
            return

    # Guard destructive commands touching git history or upstream reference checkout.
    destructive_patterns = [
        (r"\brm\s+-[a-zA-Z]*r[a-zA-Z]*f?[a-zA-Z]*\s+[^;&|]*\bupstream\b", "Command deletes the upstream/nix reference checkout."),
        (r"\bgit\s+push\s+.*(--force|-f)\b", "Force-push rewrites remote history."),
        (r"\bgit\s+reset\s+--hard\b", "git reset --hard discards uncommitted work."),
    ]
    for pattern, reason in destructive_patterns:
        if re.search(pattern, cmd):
            emit({"decision": "ask", "reason": reason})
            return

    # Hard zero-drift + zero-duplication gate on `git commit` and `git push`.
    if re.search(r"\bgit\s+(commit|push)\b", cmd):
        repo_root = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
        sync_script = os.path.join(repo_root, "scripts", "sync_stats.py")
        audit_script = os.path.join(repo_root, "scripts", "coverage_audit.sh")
        checks = []
        if os.path.isfile(sync_script):
            checks.append((["python3", "-B", sync_script, "--check"], "Doc/stat/tree/CLI drift detected. Run `python3 -B ./scripts/sync_stats.py --write` and fix missing docs."))
        if os.path.isfile(audit_script):
            checks.append((["bash", audit_script], "Coverage/smell/duplication audit failed."))
        for argv, prefix in checks:
            res = subprocess.run(argv, cwd=repo_root, capture_output=True, text=True)
            if res.returncode != 0:
                detail = (res.stderr or res.stdout).strip().replace("\n", " | ")
                emit({"decision": "deny", "reason": f"{prefix} Details: {detail}"})
                return

    emit({"decision": "allow"})

if __name__ == "__main__":
    main()
