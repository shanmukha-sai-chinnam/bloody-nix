#!/usr/bin/env python3
"""Side-by-side differential debugger comparing bloody-nix CLIs against nix 2.35.6.

Usage:
  python3 ./scripts/debug_diff.py expr 'let x = 2; in x + 3'
  python3 ./scripts/debug_diff.py expr --json '{ a = 1; b = [ 2 3 ]; }'
  python3 ./scripts/debug_diff.py file lib/attrsets.nix
  python3 ./scripts/debug_diff.py path-info /nix/store/...-nix-2.35.6
"""
import argparse
import difflib
import json
import os
import subprocess
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CACHE_DIR = os.path.expanduser("~/.cache/blood/bnix-cli")


def newest_source_mtime():
    newest = 0.0
    for dirpath, _, filenames in os.walk(os.path.join(ROOT, "crates")):
        for fn in filenames:
            if fn.endswith(".blood"):
                mt = os.path.getmtime(os.path.join(dirpath, fn))
                if mt > newest:
                    newest = mt
    return newest


def ensure_bin(name, entry, rebuild=False):
    env_key = f"BLOODY_{name.upper().replace('-', '_')}"
    from_env = os.environ.get(env_key)
    if from_env and os.path.isfile(from_env):
        return from_env
    os.makedirs(CACHE_DIR, exist_ok=True)
    out = os.path.join(CACHE_DIR, name)
    if not rebuild and os.path.isfile(out) and os.path.getmtime(out) >= newest_source_mtime():
        return out
    print(f"[build] {entry} -> {out}", file=sys.stderr)
    env = os.environ.copy()
    env["PATH"] = os.path.expanduser("~/.blood/bin") + ":" + env.get("PATH", "")
    subprocess.check_call(
        ["blood", "build", entry, "--release", "-o", out],
        cwd=ROOT,
        env=env,
    )
    return out


def run_cmd(cmd):
    t0 = time.monotonic()
    p = subprocess.run(cmd, capture_output=True, text=True)
    ms = (time.monotonic() - t0) * 1000.0
    return p.returncode, p.stdout, p.stderr, ms


def show_diff(label, ours, theirs):
    if ours == theirs:
        print(f"MATCH {label}")
        return True
    print(f"DIFF  {label}")
    for line in difflib.unified_diff(
        theirs.splitlines(keepends=True),
        ours.splitlines(keepends=True),
        fromfile="nix",
        tofile="bloody-nix",
    ):
        sys.stdout.write(line)
    if not ours.endswith("\n") or not theirs.endswith("\n"):
        print()
    return False


def cmd_eval(args):
    eval_bin = ensure_bin("bloody-nix-eval", "bloody_nix_eval.main")
    ours_cmd = [eval_bin]
    theirs_cmd = ["nix", "eval", "--impure"]
    if args.json:
        ours_cmd.append("--json")
        theirs_cmd.append("--json")
    if args.mode == "expr":
        ours_cmd += ["--expr", args.target]
        theirs_cmd += ["--expr", args.target]
    else:
        ours_cmd += ["--file", args.target]
        theirs_cmd += ["--file", args.target]

    orc, oout, oerr, oms = run_cmd(ours_cmd)
    trc, tout, terr, tms = run_cmd(theirs_cmd)
    print(f"bloody-nix-eval: exit={orc} ({oms:.1f} ms)")
    print(f"nix eval:        exit={trc} ({tms:.1f} ms)")
    if oerr.strip():
        print(f"  ours stderr: {oerr.strip()}")
    if terr.strip():
        print(f"  nix  stderr: {terr.strip()}")
    if orc != trc:
        print(f"DIFF  exit code: ours={orc} nix={trc}")
        return 1
    if orc == 0:
        return 0 if show_diff("stdout", oout, tout) else 1
    return 0


def cmd_path_info(args):
    store_bin = ensure_bin("bloody-nix-store", "bloody_nix_store.main")
    orc, oout, oerr, oms = run_cmd([store_bin, "path-info", "--json", args.target])
    trc, tout, terr, tms = run_cmd(
        ["nix", "path-info", "--json", "--json-format", "1", args.target]
    )
    print(f"bloody-nix-store: exit={orc} ({oms:.1f} ms)")
    print(f"nix path-info:    exit={trc} ({tms:.1f} ms)")
    if orc != trc:
        print(f"  ours stderr: {oerr.strip()}")
        print(f"  nix  stderr: {terr.strip()}")
        return 1
    if orc != 0:
        return 0
    ours = json.loads(oout)
    theirs = json.loads(tout)[args.target]
    ok = True
    for k in (
        "ca",
        "deriver",
        "narHash",
        "narSize",
        "references",
        "registrationTime",
        "signatures",
        "ultimate",
    ):
        if ours.get(k) != theirs.get(k):
            print(f"DIFF  field {k}: ours={ours.get(k)!r} nix={theirs.get(k)!r}")
            ok = False
    if ok:
        print("MATCH all 8 ValidPathInfo fields")
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="mode", required=True)
    for m in ("expr", "file"):
        sp = sub.add_parser(m)
        sp.add_argument("--json", action="store_true")
        sp.add_argument("target")
    pi = sub.add_parser("path-info")
    pi.add_argument("target")
    args = ap.parse_args()
    if args.mode in ("expr", "file"):
        sys.exit(cmd_eval(args))
    sys.exit(cmd_path_info(args))


if __name__ == "__main__":
    main()
