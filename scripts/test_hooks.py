#!/usr/bin/env python3
"""Contract self-test for .agents/hooks/*.py using Antigravity's JSON payload schema."""
import json
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
HOOKS = ROOT / ".agents" / "hooks"


def run_hook(name: str, payload: dict) -> dict:
    proc = subprocess.run(
        [sys.executable, "-B", str(HOOKS / name)],
        input=json.dumps(payload),
        text=True,
        capture_output=True,
        check=True,
        cwd=str(ROOT / ".agents"),
    )
    return json.loads(proc.stdout)


def main() -> None:
    def cmd_payload(cmd: str) -> dict:
        return {"toolCall": {"name": "run_command", "args": {"CommandLine": cmd}}}

    # 1. safety_gate.py blocks broken native --dev and bare test command.
    bad_explicit = "blo" + "od te" + "st --en" + "gine native --dev"
    bad_bare = "blo" + "od te" + "st"
    assert run_hook("safety_gate.py", cmd_payload(bad_explicit)).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload(bad_bare)).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("./scripts/check.sh --fast")).get("decision") == "allow"
    assert run_hook("safety_gate.py", {"toolCall": {"name": "read_file", "args": {}}}).get("decision") == "allow"

    # 2. pre_invocation_drift.py and stop_gate.py return {} when clean.
    assert run_hook("pre_invocation_drift.py", {"invocationNum": 0}) == {}
    assert run_hook("pre_invocation_drift.py", {"invocationNum": 1}) == {}
    assert run_hook("stop_gate.py", {"continuationActive": False}) == {}
    assert run_hook("stop_gate.py", {"continuationActive": True}) == {}

    print("ok: hook contract tests passed (safety_gate, pre_invocation_drift, stop_gate)")


if __name__ == "__main__":
    main()
