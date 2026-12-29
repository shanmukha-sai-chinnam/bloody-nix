#!/usr/bin/env python3
"""Record and verify a passing full `scripts/check.sh` fingerprint for the current
working tree or worktree. Scoped to Blood code, lockfiles, workspace manifest,
and the `BLOOD_*` toolchain pin in `.github/workflows/ci.yml`.

Usage:
  python3 -B ./scripts/verify_stamp.py write
  python3 -B ./scripts/verify_stamp.py check
  python3 -B ./scripts/verify_stamp.py needs-check
"""
import hashlib
import os
import pathlib
import re
import subprocess
import sys

STAMP_NAME = "bnix-verified-hash"
WATCH_FILES = {"package.lock", "workspace.blood"}
CI_FILE = ".github/workflows/ci.yml"


def git(args, cwd):
    return subprocess.check_output(
        ["git", *args], cwd=cwd, text=True, stderr=subprocess.DEVNULL, timeout=4
    )


def repo_root(start=None):
    cwd = start or os.getcwd()
    try:
        return git(["rev-parse", "--show-toplevel"], cwd).strip()
    except Exception:
        return os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))


def stamp_path(root):
    p = git(["rev-parse", "--git-path", STAMP_NAME], root).strip()
    return p if os.path.isabs(p) else os.path.join(root, p)


def changed_paths(root):
    """Return sorted relative paths of modified, staged, or untracked files."""
    out = git(["status", "--porcelain", "-uall"], root)
    paths = set()
    for line in out.splitlines():
        if len(line) < 4:
            continue
        entry = line[3:]
        if " -> " in entry:
            old, new = entry.split(" -> ", 1)
            paths.add(old.strip().strip('"'))
            paths.add(new.strip().strip('"'))
        else:
            paths.add(entry.strip().strip('"'))
    return sorted(paths)


def ci_pin_lines(text):
    return "\n".join(
        line.strip()
        for line in text.splitlines()
        if re.match(r"^\s*BLOOD_(VERSION|ARCHIVE|SHA256):", line)
    )


def is_ci_pin_dirty(root):
    try:
        diff = git(["diff", "HEAD", "--", CI_FILE], root)
    except Exception:
        return False
    return bool(re.search(r"^[+-]\s*BLOOD_(VERSION|ARCHIVE|SHA256):", diff, re.M))


def relevant_dirty_paths(root):
    hits = []
    for rel in changed_paths(root):
        if rel.endswith(".blood") or rel in WATCH_FILES:
            hits.append(rel)
        elif rel == CI_FILE and is_ci_pin_dirty(root):
            hits.append(rel)
    return hits


def fingerprint(root):
    """Hash HEAD + dirty relevant files (contents or deletion marker) + CI BLOOD_* pin."""
    h = hashlib.sha256()
    try:
        head = git(["rev-parse", "HEAD"], root).strip()
    except Exception:
        head = "NO_HEAD"
    h.update(f"HEAD:{head}\n".encode("utf-8"))

    ci_path = pathlib.Path(root) / CI_FILE
    if ci_path.is_file():
        h.update(b"CI_PIN:")
        h.update(ci_pin_lines(ci_path.read_text(encoding="utf-8", errors="replace")).encode("utf-8"))
        h.update(b"\n")

    for rel in relevant_dirty_paths(root):
        h.update(f"FILE:{rel}\n".encode("utf-8"))
        full = pathlib.Path(root) / rel
        if full.is_file():
            h.update(full.read_bytes())
        else:
            h.update(b"<MISSING>")
        h.update(b"\n")
    return h.hexdigest()


def main(argv):
    mode = argv[1] if len(argv) > 1 else "check"
    root = repo_root(argv[2] if len(argv) > 2 else None)

    if mode == "needs-check":
        dirty = relevant_dirty_paths(root)
        if dirty:
            print("\n".join(dirty))
            return 0
        return 1

    if mode == "write":
        sp = stamp_path(root)
        digest = fingerprint(root)
        pathlib.Path(sp).write_text(digest + "\n", encoding="utf-8")
        print(f"ok: recorded verification stamp ({digest[:12]})")
        return 0

    if mode == "check":
        dirty = relevant_dirty_paths(root)
        if not dirty:
            return 0
        sp = pathlib.Path(stamp_path(root))
        if not sp.is_file():
            print(f"missing verification stamp for: {', '.join(dirty[:5])}", file=sys.stderr)
            return 1
        recorded = sp.read_text(encoding="utf-8").strip()
        current = fingerprint(root)
        if recorded != current:
            print(f"stale verification stamp for: {', '.join(dirty[:5])}", file=sys.stderr)
            return 1
        return 0

    print("usage: verify_stamp.py {write|check|needs-check} [repo_root]", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
