#!/usr/bin/env python3
"""PreInvocation hook for bloody-nix: silent when clean, injects a single concise
drift alert on invocationNum == 0 if docs/stats/tree/CLIs have drifted.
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

    if payload.get("invocationNum", 0) != 0:
        sys.stdout.write("{}")
        return

    paths = payload.get("workspacePaths") or []
    root = paths[0] if paths else os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
    sync_script = os.path.join(root, "scripts", "sync_stats.py")
    if not os.path.isfile(sync_script):
        sys.stdout.write("{}")
        return

    try:
        res = subprocess.run(
            ["python3", "-B", sync_script, "--check"],
            cwd=root,
            capture_output=True,
            text=True,
            timeout=3,
        )
    except Exception:
        sys.stdout.write("{}")
        return

    if res.returncode == 0:
        sys.stdout.write("{}")
        return

    first = (res.stderr or res.stdout).strip().splitlines()[0]
    sys.stdout.write(json.dumps({
        "injectSteps": [
            {
                "systemMessage": {
                    "systemMessage": f"DRIFT_DETECTED: {first}. Run `python3 -B ./scripts/sync_stats.py --write` when finishing edits.",
                }
            }
        ]
    }))


if __name__ == "__main__":
    main()
