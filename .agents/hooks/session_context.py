#!/usr/bin/env python3
"""SessionStart hook for bloody-nix: injects live repo truth, drift status,
top unchecked roadmap items, and cached Blood release check.
"""
import json
import os
import re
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
        return f" UPDATE_AVAILABLE={cur}->{latest} (run /blood-upgrade in a new worktree upgrade/blood-{latest})"
    return ""


def live_truth(root):
    try:
        res = subprocess.run(
            ["python3", "-B", os.path.join(root, "scripts", "sync_stats.py"), "--check"],
            cwd=root,
            capture_output=True,
            text=True,
            timeout=4,
        )
        if res.returncode == 0:
            return res.stdout.strip()
        drift = (res.stderr or res.stdout).strip().splitlines()[0]
        return f"DRIFT_DETECTED ({drift})"
    except Exception:
        return "stats unavailable"


def next_roadmap_items(root, limit=3):
    path = os.path.join(root, "docs", "roadmap.md")
    if not os.path.isfile(path):
        return []
    items = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^\s*-\s+\[ \]\s+(.+)$", line)
            if m:
                items.append(m.group(1).strip())
                if len(items) >= limit:
                    break
    return items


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
    blood_ver = sh('PATH="$HOME/.blood/bin:$PATH" blood --version', root) or "blood not on PATH"
    update_note = check_latest_blood(blood_ver)
    truth = live_truth(root)
    next_items = next_roadmap_items(root, limit=3)
    next_str = " | ".join(next_items) if next_items else "none"

    msg = (
        f"bloody-nix context: HEAD={head} ({dirty}), {truth}, toolchain={blood_ver}.{update_note} "
        f"Next [ ] roadmap items: {next_str}. "
        "Gates enforced on commit/push (sync_stats.py --check + coverage_audit.sh + .githooks/pre-push). "
        "Fast loop: ./scripts/check.sh --fast. Full gate: ./scripts/check.sh --sanitizers."
    )
    sys.stdout.write(json.dumps({
        "injectSteps": [
            {"systemMessage": {"systemMessage": msg}}
        ]
    }))


if __name__ == "__main__":
    main()
