#!/usr/bin/env python3
"""Deterministic grammar-based differential fuzzer: bloody-nix-eval vs nix 2.35.6."""
import argparse
import random
import shutil
import subprocess
import sys


def gen_int(rng, depth):
    if depth <= 0 or rng.random() < 0.45:
        return str(rng.randint(0, 20))
    op = rng.choice(["+", "-", "*"])
    lhs = gen_int(rng, depth - 1)
    rhs = gen_int(rng, depth - 1)
    if op == "-" and rng.random() < 0.3:
        return f"({lhs} - {rhs})"
    return f"{lhs} {op} {rhs}"


def gen_bool(rng, depth):
    if depth <= 0 or rng.random() < 0.35:
        return rng.choice(["true", "false"])
    kind = rng.choice(["cmp", "and", "or", "impl", "not", "eq"])
    if kind == "cmp":
        op = rng.choice(["<", "<=", ">", ">="])
        return f"({gen_int(rng, 1)} {op} {gen_int(rng, 1)})"
    if kind == "eq":
        op = rng.choice(["==", "!="])
        return f"({gen_int(rng, 1)} {op} {gen_int(rng, 1)})"
    if kind == "not":
        return f"!({gen_bool(rng, depth - 1)})"
    op = {"and": "&&", "or": "||", "impl": "->"}[kind]
    return f"({gen_bool(rng, depth - 1)} {op} {gen_bool(rng, depth - 1)})"


def gen_expr(rng, depth=2):
    choice = rng.choice([
        "int", "bool", "list", "attr", "let", "if", "rec", "update", "has",
        "lambda", "with_inh", "builtins_list", "builtins_attrs", "builtins_str",
        "builtins_extra",
    ])
    if choice == "builtins_extra":
        a, b = rng.randint(-15, 25), rng.randint(1, 9)
        if rng.random() < 0.5:
            b = -b
        v = rng.choice(["1.2.3pre1-rc2", "", "2.3a", "01..2", "10.0-alpha3"])
        return (
            f'{{ sv = builtins.splitVersion "{v}"; '
            f'dv = builtins.div {a} ({b}); '
            f'ba = builtins.bitAnd {abs(a)} {abs(b)}; '
            f'bo = builtins.bitOr {abs(a)} {abs(b)}; '
            f'bx = builtins.bitXor {abs(a)} {abs(b)}; '
            f'zw = builtins.zipAttrsWith (n: vs: {{ inherit n vs; }}) [ {{ a = {a}; b = {b}; }} {{ a = {abs(b)}; c = 0; }} ]; '
            f'sq = builtins.seq {a} {b}; '
            f'ds = builtins.deepSeq [ {a} {b} ] 7; '
            f'ec = builtins.addErrorContext "c" {a}; '
            f'hc = builtins.hasContext "{v}"; '
            f'uc = builtins.unsafeDiscardStringContext "{v}"; }}'
        )
    if choice == "builtins_list":
        xs = " ".join(str(rng.randint(0, 9)) for _ in range(rng.randint(0, 5)))
        t = rng.randint(1, 7)
        op = rng.choice(["sort", "partition", "groupBy"])
        if op == "sort":
            return f"builtins.sort (a: b: a < b) [ {xs} ]"
        if op == "partition":
            return f"builtins.partition (x: x >= {t}) [ {xs} ]"
        return f'builtins.groupBy (x: if x >= {t} then "hi" else "lo") [ {xs} ]'
    if choice == "builtins_attrs":
        a, b, c = rng.randint(0, 9), rng.randint(0, 9), rng.randint(0, 9)
        return (
            f"let s = {{ a = {a}; b = {b}; }}; t = {{ b = {c}; c = {a}; }}; "
            f"in {{ av = builtins.attrValues s; ia = builtins.intersectAttrs s t; "
            f"ma = builtins.mapAttrs (k: v: v + 1) s; "
            f"fa = builtins.functionArgs ({{ x, y ? 1, ... }}: x + y); }}"
        )
    if choice == "builtins_str":
        s = rng.choice(["ab", "aab", "foo-bar", "", "x"])
        return (
            f'{{ rs = builtins.replaceStrings [ "" "a" "foo" ] [ "-" "b" "baz" ] "{s}"; '
            f'ph = builtins.placeholder "{rng.choice(["out", "dev", "lib"])}"; '
            f'ar = builtins.add {rng.randint(0, 20)} (builtins.mul {rng.randint(0, 5)} (builtins.sub {rng.randint(0, 10)} 3)); '
            f'lt = builtins.lessThan {rng.randint(0, 9)} {rng.randint(0, 9)}; }}'
        )
    if choice == "int":
        return gen_int(rng, depth)
    if choice == "bool":
        return gen_bool(rng, depth)
    if choice == "list":
        n = rng.randint(0, 3)
        items = " ".join(f"({gen_int(rng, 0)})" for _ in range(n))
        base = f"[ {items} ]"
        if rng.random() < 0.5:
            return f"{base} ++ [ {rng.randint(0, 9)} ]"
        return base
    if choice == "attr":
        return f"{{ a = {gen_int(rng, 1)}; b = {gen_bool(rng, 1)}; }}"
    if choice == "rec":
        v = rng.randint(1, 10)
        return f"rec {{ x = {v}; y = x + {rng.randint(1, 5)}; }}"
    if choice == "update":
        return f"{{ a = {rng.randint(0, 9)}; b = {rng.randint(0, 9)}; }} // {{ b = {rng.randint(0, 9)}; c = true; }}"
    if choice == "has":
        k = rng.choice(["a", "b", "c"])
        return f"{{ a = {{ b = 1; }}; }} ? a.{k}"
    if choice == "if":
        return f"if {gen_bool(rng, 1)} then {gen_int(rng, 1)} else {gen_int(rng, 1)}"
    if choice == "lambda":
        a = rng.randint(1, 9)
        b = rng.randint(1, 9)
        return f"let f = x: y: x + y + {a}; g = {{ u, v ? u + 1, ... }}: u * v; in {{ r = f {b} {a}; q = g {{ u = {a}; extra = 0; }}; }}"
    if choice == "with_inh":
        a = rng.randint(1, 9)
        b = rng.randint(1, 9)
        return f"let s = {{ a = {a}; b = {b}; }}; in with s; {{ inherit a; sum = a + b; }}"
    v1 = rng.randint(1, 10)
    v2 = rng.randint(1, 10)
    return f"let x = {v1}; y = x + {v2}; in {{ s = x + y; ok = x <= y; }}"


def run_bin(cmd):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=5)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--eval-bin", required=True)
    ap.add_argument("--count", type=int, default=80)
    ap.add_argument("--seed", type=int, default=20261225)
    args = ap.parse_args()

    if shutil.which("nix") is None:
        print("note: nix not found on PATH; skipping differential fuzzer")
        return 0

    rng = random.Random(args.seed)
    checked = 0
    for i in range(args.count):
        expr = gen_expr(rng, depth=2)
        ours_p = run_bin([args.eval_bin, "--expr", expr])
        nix_p = run_bin(["nix", "eval", "--expr", expr])
        if ours_p.returncode != nix_p.returncode or ours_p.stdout != nix_p.stdout:
            print(f"DIFF FUZZ FAIL (seed={args.seed} case={i}): {expr}", file=sys.stderr)
            print(f"  ours rc={ours_p.returncode} out={ours_p.stdout!r} err={ours_p.stderr!r}", file=sys.stderr)
            print(f"  nix  rc={nix_p.returncode} out={nix_p.stdout!r} err={nix_p.stderr!r}", file=sys.stderr)
            return 1

        if ours_p.returncode == 0:
            ours_j = run_bin([args.eval_bin, "--json", "--expr", expr])
            nix_j = run_bin(["nix", "eval", "--json", "--expr", expr])
            if ours_j.returncode != nix_j.returncode or ours_j.stdout != nix_j.stdout:
                print(f"DIFF FUZZ JSON FAIL (seed={args.seed} case={i}): {expr}", file=sys.stderr)
                print(f"  ours rc={ours_j.returncode} out={ours_j.stdout!r} err={ours_j.stderr!r}", file=sys.stderr)
                print(f"  nix  rc={nix_j.returncode} out={nix_j.stdout!r} err={nix_j.stderr!r}", file=sys.stderr)
                return 1
        checked += 1

    print(f"ok: differential fuzz passed ({checked} random exprs vs nix 2.35.6, seed={args.seed})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
