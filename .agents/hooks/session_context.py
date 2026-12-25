#!/usr/bin/env python3
"""SessionStart hook for bloody-nix: injects a compact live repo snapshot."""
import json
import os
import subprocess
import sys

def sh(cmd, cwd):
    try:
        return subprocess.check_output(cmd, shell=True, cwd=cwd, text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        return ""

def main():
    try:
        payload = json.load(sys.stdin)
    except Exception:
        sys.stdout.write("{}")
        return

    paths = payload.get("workspacePaths") or []
    root = paths[0] if paths else os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

    head = sh("git rev-parse --short HEAD", root) or "unknown"
    dirty = "dirty" if sh("git status --porcelain", root) else "clean"
    mods = sh("ls -1 crates/nix-util/*.blood 2>/dev/null | grep -v '_tests\\.blood$' | grep -v '^crates/nix-util/lib\\.blood$' | grep -v '^crates/nix-util/package\\.blood$' | wc -l", root) or "?"
    tests = sh("grep -rn 'test \"' crates/*/*_tests.blood 2>/dev/null | wc -l", root) or "?"
    blood_ver = sh('PATH="$HOME/.blood/bin:$PATH" blood --version', root) or "blood not on PATH"

    msg = (
        f"bloody-nix context: HEAD={head} ({dirty}), nix_util={mods} modules, "
        f"{tests} tests, toolchain={blood_ver}. "
        "Verify with ./scripts/check.sh. Skills available in .agents/skills/ "
        "(port-nix-module, bloody-nix-audit, release-and-pages)."
    )
    sys.stdout.write(json.dumps({
        "injectSteps": [
            {"systemMessage": {"systemMessage": msg}}
        ]
    }))

if __name__ == "__main__":
    main()
