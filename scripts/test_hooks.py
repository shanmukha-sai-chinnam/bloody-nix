#!/usr/bin/env python3
"""Contract self-test for .agents/hooks/*.py and scripts/verify_stamp.py."""
import json
import pathlib
import subprocess
import sys
import tempfile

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
    def cmd_payload(cmd: str, ws: str | None = None) -> dict:
        p = {"toolCall": {"name": "run_command", "args": {"CommandLine": cmd}}}
        if ws:
            p["workspacePaths"] = [ws]
        return p

    # 1. safety_gate.py blocks broken native --dev and bare test command.
    bad_explicit = "blo" + "od te" + "st --en" + "gine native --dev"
    bad_bare = "blo" + "od te" + "st"
    assert run_hook("safety_gate.py", cmd_payload(bad_explicit)).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload(bad_bare)).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("./scripts/check.sh --fast")).get("decision") == "allow"
    assert run_hook("safety_gate.py", {"toolCall": {"name": "read_file", "args": {}}}).get("decision") == "allow"

    # 2. PR-only push & release publishing gates.
    assert run_hook("safety_gate.py", cmd_payload("git push origin main")).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("git push origin HEAD:main")).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("git push origin refs/heads/main")).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("git push --force origin main")).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("git push --tags")).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("git push origin v0.5.0")).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("git push origin refs/tags/v0.5.0")).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("gh release create v0.5.0")).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("gh release upload v0.5.0 foo")).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("gh release delete v0.5.0")).get("decision") == "deny"
    assert run_hook("safety_gate.py", cmd_payload("gh release view v0.4.0")).get("decision") == "allow"
    assert run_hook("safety_gate.py", cmd_payload("git push origin upgrade/blood-0.0.27")).get("decision") == "allow"
    assert run_hook("safety_gate.py", cmd_payload("git push --force origin upgrade/blood-0.0.27")).get("decision") == "ask"

    # 3. Bare `git push` blocked when current branch is `main`, allowed on feature branch.
    with tempfile.TemporaryDirectory(prefix="bnix-hook-test-") as td:
        subprocess.check_call(["git", "init", "-b", "main"], cwd=td, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        assert run_hook("safety_gate.py", cmd_payload("git push", ws=td)).get("decision") == "deny"
        assert run_hook("safety_gate.py", cmd_payload("git push origin HEAD", ws=td)).get("decision") == "deny"
        subprocess.check_call(["git", "checkout", "-b", "upgrade/blood-test"], cwd=td, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        assert run_hook("safety_gate.py", cmd_payload("git push", ws=td)).get("decision") == "allow"

        # 4. verify_stamp.py triggers on .blood changes and clears after write.
        vs = str(ROOT / "scripts" / "verify_stamp.py")
        assert subprocess.run([sys.executable, "-B", vs, "check", td]).returncode == 0
        (pathlib.Path(td) / "foo.blood").write_text("pub fn f() -> u64 { 1 }\n", encoding="utf-8")
        assert subprocess.run([sys.executable, "-B", vs, "check", td], stderr=subprocess.DEVNULL).returncode == 1
        assert subprocess.run([sys.executable, "-B", vs, "write", td], stdout=subprocess.DEVNULL).returncode == 0
        assert subprocess.run([sys.executable, "-B", vs, "check", td]).returncode == 0
        # Editing foo.blood again invalidates the stamp.
        (pathlib.Path(td) / "foo.blood").write_text("pub fn f() -> u64 { 2 }\n", encoding="utf-8")
        assert subprocess.run([sys.executable, "-B", vs, "check", td], stderr=subprocess.DEVNULL).returncode == 1

        # 5. stop_gate.py skips when fullyIdle=False, blocks dirty unverified .blood, and allows clean repos.
        assert run_hook("stop_gate.py", {"continuationActive": False, "fullyIdle": True, "terminationReason": "NO_TOOL_CALL", "workspacePaths": [td]}).get("decision") == "continue"
        assert run_hook("stop_gate.py", {"continuationActive": False, "fullyIdle": False, "terminationReason": "NO_TOOL_CALL", "workspacePaths": [td]}) == {}
        assert run_hook("stop_gate.py", {"continuationActive": True, "fullyIdle": True, "terminationReason": "NO_TOOL_CALL", "workspacePaths": [td]}) == {}
        assert subprocess.run([sys.executable, "-B", vs, "write", td], stdout=subprocess.DEVNULL).returncode == 0
        assert run_hook("stop_gate.py", {"continuationActive": False, "fullyIdle": True, "terminationReason": "NO_TOOL_CALL", "workspacePaths": [td]}) == {}

    # 6. Subagent worktrees skip sync_stats/verify_stamp on commit/stop (still enforced on push/parent).
    with tempfile.TemporaryDirectory(prefix="subagent-test-") as swt:
        subprocess.check_call(["git", "init", "-b", "feat/sub"], cwd=swt, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        (pathlib.Path(swt) / "scripts").mkdir()
        (pathlib.Path(swt) / "scripts" / "sync_stats.py").write_text("import sys; sys.exit(1)\n", encoding="utf-8")
        (pathlib.Path(swt) / "foo.blood").write_text("pub fn f() -> u64 { 1 }\n", encoding="utf-8")
        assert run_hook("safety_gate.py", cmd_payload("git commit -m x", ws=swt)).get("decision") == "allow"
        assert run_hook("safety_gate.py", cmd_payload("git push origin feat/sub", ws=swt)).get("decision") == "deny"
        assert run_hook("stop_gate.py", {"continuationActive": False, "fullyIdle": True, "terminationReason": "NO_TOOL_CALL", "workspacePaths": [swt]}) == {}

    # 7. pre_invocation_drift.py returns {} when clean or invocationNum != 0.
    assert run_hook("pre_invocation_drift.py", {"invocationNum": 0}) == {}
    assert run_hook("pre_invocation_drift.py", {"invocationNum": 1}) == {}

    print("ok: hook contract tests passed (safety_gate, pre_invocation_drift, stop_gate, verify_stamp)")


if __name__ == "__main__":
    main()
