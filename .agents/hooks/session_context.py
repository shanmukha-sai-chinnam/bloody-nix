#!/usr/bin/env python3
"""SessionStart hook for bloody-nix: injects live repo snapshot and cached Blood release check."""
import json
import os
import subprocess
import sys
import time

CACHE_PATH = os.path.expanduser("~/.cache/blood/bnix_latest_release.json")
CACHE_TTL_SEC = 86400


def sh(cmd, cwd, timeout=4):
    try:
        return subprocess.check_output(
            cmd, shell=True, cwd=cwd, text=True, stderr=subprocess.DEVNULL, timeout=timeout
        ).strip()
    except Exception:
        return ""


def check_latest_blood(installed_ver):
    if not installed_ver or installed_ver == "blood not on PATH":
        return ""
    now = time.time()
    latest = ""
    try:
        if os.path.exists(CACHE_PATH):
            with open(CACHE_PATH) as f:
                data = json.load(f)
            if now - data.get("ts", 0) < CACHE_TTL_SEC:
                latest = data.get("latest", "")
    except Exception:
        pass
    if not latest:
        raw = sh(
            "curl -fsSL --max-time 2 https://api.github.com/repos/anomalyco/blood/releases/latest",
            "/",
            timeout=3,
        )
        if raw:
            try:
                latest = json.loads(raw).get("tag_name", "").lstrip("v")
                os.makedirs(os.path.dirname(CACHE_PATH), exist_ok=True)
                with open(CACHE_PATH, "w") as f:
                    json.dump({"ts": now, "latest": latest}, f)
            except Exception:
                pass
    parts = installed_ver.split()
    cur = parts[1] if len(parts) > 1 else ""
    if latest and cur and latest != cur:
        return f" UPDATE_AVAILABLE={cur}->{latest} (run ./scripts/upgrade_blood.sh --apply)"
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
    util_m = sh("find crates/nix-util -maxdepth 1 -type f -name '*.blood' ! -name '*_tests.blood' ! -name 'lib.blood' ! -name 'package.blood' 2>/dev/null | wc -l", root) or "?"
    util_os_m = sh("find crates/nix-util-os -maxdepth 1 -type f -name '*.blood' ! -name '*_tests.blood' ! -name 'lib.blood' ! -name 'package.blood' 2>/dev/null | wc -l", root) or "?"
    store_m = sh("find crates/nix-store -maxdepth 1 -type f -name '*.blood' ! -name '*_tests.blood' ! -name 'lib.blood' ! -name 'package.blood' 2>/dev/null | wc -l", root) or "?"
    store_os_m = sh("find crates/nix-store-os -maxdepth 1 -type f -name '*.blood' ! -name '*_tests.blood' ! -name 'lib.blood' ! -name 'package.blood' 2>/dev/null | wc -l", root) or "?"
    expr_m = sh("find crates/nix-expr -maxdepth 1 -type f -name '*.blood' ! -name '*_tests.blood' ! -name 'lib.blood' ! -name 'package.blood' 2>/dev/null | wc -l", root) or "?"
    tests = sh("grep -rn '^test \"' crates/*/*_tests.blood 2>/dev/null | wc -l", root) or "?"
    blood_ver = sh('PATH="$HOME/.blood/bin:$PATH" blood --version', root) or "blood not on PATH"
    update_note = check_latest_blood(blood_ver)

    msg = (
        f"bloody-nix context: HEAD={head} ({dirty}), "
        f"crates=(nix_util:{util_m}, nix_util_os:{util_os_m}, nix_store:{store_m}, nix_store_os:{store_os_m}, nix_expr:{expr_m}), "
        f"{tests} tests, toolchain={blood_ver}.{update_note} "
        "Fast loop: ./scripts/check.sh --fast. Full gate: ./scripts/check.sh --sanitizers. Sync docs: python3 ./scripts/sync_stats.py --write. "
        "Skills in .agents/skills/ (e2e-port-workflow, plan-and-search, port-nix-module, debug-blood, upgrade-blood, bloody-nix-audit, release-and-pages)."
    )
    sys.stdout.write(json.dumps({
        "injectSteps": [
            {"systemMessage": {"systemMessage": msg}}
        ]
    }))


if __name__ == "__main__":
    main()
