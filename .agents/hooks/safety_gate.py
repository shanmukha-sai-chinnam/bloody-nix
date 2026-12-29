#!/usr/bin/env python3
"""PreToolUse hook for bloody-nix:
- Blocks bare `blood test` and `--engine native --dev` (NixOS-WSL ld.bfd TLS mismatch).
- Blocks pushes to `main`, tag pushes, and `gh release` mutations (PR-only policy).
- Asks confirmation before destructive git/`upstream` commands.
- Enforces `sync_stats.py --check` + `coverage_audit.sh` on `git commit` / `git push`.
"""
import json
import os
import re
import shlex
import subprocess
import sys

def is_subagent_worktree(root):
    norm = root.replace("\\", "/").rstrip("/")
    return "subagent-" in os.path.basename(norm) or "/worktrees/" in norm


def emit(obj):
    sys.stdout.write(json.dumps(obj))

PUSH_VALUE_FLAGS = {"--repo", "--receive-pack", "--exec", "-o", "--push-option", "-c"}


def split_segments(cmd):
    return [s.strip() for s in re.split(r"(?:&&|\|\||[;\n|])", cmd) if s.strip()]


def current_branch(cwd):
    try:
        return subprocess.check_output(
            ["git", "branch", "--show-current"],
            cwd=cwd,
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=3,
        ).strip()
    except Exception:
        return ""


def check_git_push_segment(seg, base_cwd):
    try:
        tokens = shlex.split(seg)
    except ValueError:
        return None
    if not tokens:
        return None

    # Locate `git` (skipping leading KEY=VAL env assignments).
    i = 0
    while i < len(tokens) and re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", tokens[i]):
        i += 1
    if i >= len(tokens) or os.path.basename(tokens[i]) != "git":
        return None

    i += 1
    target_cwd = base_cwd
    # Parse global git options before subcommand.
    while i < len(tokens) and tokens[i].startswith("-"):
        if tokens[i] == "-C" and i + 1 < len(tokens):
            d = tokens[i + 1]
            target_cwd = d if os.path.isabs(d) else os.path.join(base_cwd, d)
            i += 2
        elif tokens[i] in ("-c", "--git-dir", "--work-tree", "--namespace") and i + 1 < len(tokens):
            i += 2
        else:
            i += 1

    if i >= len(tokens) or tokens[i] != "push":
        return None

    rest = tokens[i + 1 :]
    positionals = []
    j = 0
    while j < len(rest):
        tok = rest[j]
        if tok == "--":
            positionals.extend(rest[j + 1 :])
            break
        if tok in ("--tags", "--mirror", "--all"):
            return (
                "deny",
                f"PR-only policy: `git push {tok}` is blocked. Push an explicit non-main branch instead.",
            )
        if tok in PUSH_VALUE_FLAGS:
            j += 2
            continue
        if tok.startswith("-"):
            j += 1
            continue
        positionals.append(tok)
        j += 1

    refspecs = positionals[1:] if len(positionals) >= 2 else []
    if not refspecs:
        br = current_branch(target_cwd)
        if br == "main" or not br:
            label = "main" if br == "main" else "an undetermined branch"
            return (
                "deny",
                f"PR-only policy: bare `git push` on {label} is blocked. Switch to a feature/upgrade branch (e.g. `upgrade/blood-<ver>`) and push it explicitly.",
            )
        return None

    for ref in refspecs:
        cleaned = ref.lstrip("+")
        dst = cleaned.split(":", 1)[1] if ":" in cleaned else cleaned
        if dst in ("main", "refs/heads/main"):
            return (
                "deny",
                "PR-only policy: direct pushes to `main` are blocked. Push to a branch and open a pull request.",
            )
        if dst.startswith("refs/tags/") or re.match(r"^v\d+\.\d+", dst):
            return (
                "deny",
                f"Release policy: pushing tag `{dst}` is blocked. Ask the user before tagging or publishing a release.",
            )
        if dst == "HEAD":
            br = current_branch(target_cwd)
            if br == "main" or not br:
                return (
                    "deny",
                    "PR-only policy: pushing `HEAD` while on `main` (or undetermined branch) is blocked.",
                )
    return None


def check_gh_release(seg):
    try:
        tokens = shlex.split(seg)
    except ValueError:
        return None
    i = 0
    while i < len(tokens) and re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", tokens[i]):
        i += 1
    if i + 2 < len(tokens) and os.path.basename(tokens[i]) == "gh" and tokens[i + 1] == "release":
        if tokens[i + 2] in ("create", "upload", "edit", "delete"):
            return (
                "deny",
                f"Release policy: `gh release {tokens[i + 2]}` is blocked. Ask the user before publishing or modifying releases.",
            )
    return None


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
    paths = payload.get("workspacePaths") or []
    repo_root = paths[0] if paths else os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

    # Block bare `blood test` or explicit `--engine native --dev` (ld.bfd TLS mismatch on NixOS-WSL).
    if re.search(r"\bblood\s+test\b", cmd):
        if re.search(r"--dev\b", cmd) and re.search(r"--engine\s+native\b", cmd):
            emit({
                "decision": "deny",
                "reason": "blood test --engine native --dev fails linking on NixOS-WSL (ld.bfd binutils 2.46 + clang 23.1.7 TLS mismatch). Use ./scripts/check.sh, BLOOD_TEST_VM=1 blood test --release, or blood test --engine native --release.",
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

    # Track simple `cd <dir>` across chained segments so branch detection checks the right worktree.
    cwd = repo_root
    for seg in split_segments(cmd):
        cd_m = re.match(r"^cd\s+(.+)$", seg)
        if cd_m:
            raw_dir = cd_m.group(1).strip().strip('"').strip("'")
            if raw_dir and not raw_dir.startswith("$"):
                cwd = raw_dir if os.path.isabs(raw_dir) else os.path.normpath(os.path.join(cwd, raw_dir))
            continue

        push_verdict = check_git_push_segment(seg, cwd)
        if push_verdict:
            emit({"decision": push_verdict[0], "reason": push_verdict[1]})
            return

        rel_verdict = check_gh_release(seg)
        if rel_verdict:
            emit({"decision": rel_verdict[0], "reason": rel_verdict[1]})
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
    # Isolated `subagent-*` worktrees defer `sync_stats.py --check` to parent integration on `git commit`,
    # while still enforcing `coverage_audit.sh` everywhere and both checks on every `git push`.
    if re.search(r"\bgit\s+(commit|push)\b", cmd):
        is_push = bool(re.search(r"\bgit\s+push\b", cmd))
        skip_sync = (not is_push) and is_subagent_worktree(repo_root)
        sync_script = os.path.join(repo_root, "scripts", "sync_stats.py")
        audit_script = os.path.join(repo_root, "scripts", "coverage_audit.sh")
        checks = []
        if (not skip_sync) and os.path.isfile(sync_script):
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
