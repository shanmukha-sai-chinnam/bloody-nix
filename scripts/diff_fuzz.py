#!/usr/bin/env python3
"""Deterministic grammar-based differential fuzzer: bloody-nix-eval vs nix 2.35.6."""
import argparse
import os
import random
import shutil
import subprocess
import sys
import tempfile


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


def gen_expr(rng, depth=2, fixtures=None):
    choice = rng.choice([
        "int", "bool", "list", "attr", "let", "if", "rec", "update", "has",
        "lambda", "with_inh", "builtins_list", "builtins_attrs", "builtins_str",
        "builtins_extra", "builtins_regex", "builtins_toml", "builtins_closure",
        "builtins_context", "builtins_hash_fs", "builtins_constants",
        "builtins_m1_more",
    ])
    if choice == "builtins_m1_more" and fixtures is not None:
        fpath = fixtures["file"]
        dpath = fixtures["dir"]
        modp = fixtures["mod_nix"]
        sp = fixtures.get("store_path")
        ge = f'ge = builtins.getEnv "BNIX_UNSET_FUZZ_VAR"; '
        si = f'si = builtins.scopedImport {{ x = {rng.randint(1, 9)}; y = {rng.randint(1, 9)}; }} "{modp}"; '
        bp = f'bp = builtins.toString (builtins.path {{ path = "{fpath}"; name = "fz-file"; recursive = false; }}); '
        fs_ = f'fs = builtins.toString (builtins.filterSource (p: t: builtins.baseNameOf p != "skip") "{dpath}"); '
        sp_part = f'sp = builtins.getContext (builtins.storePath "{sp}"); ' if sp else ''
        return f'{{ {ge}{si}{bp}{fs_}{sp_part}np = builtins.isList builtins.nixPath; }}'
    if choice == "builtins_regex":
        pat, text = rng.choice([
            ("([a-z]+)([0-9]+)?", "abc123"),
            ("([a-z]+)([0-9]+)?", "abc"),
            ("foo|foobar", "foobar"),
            ("ab", "abc"),
            ("([a-z]+)=([0-9]+)", "x=42"),
            ("([0-9]+)", "a1b22c333"),
            ("(a)(b)", "xabyabz"),
            ("z+", "abc"),
        ])
        if rng.random() < 0.5:
            return f'builtins.match "{pat}" "{text}"'
        return f'builtins.split "{pat}" "{text}"'
    if choice == "builtins_toml":
        doc = rng.choice([
            'a = 1\\nb = true\\n[s]\\nx = \\"hi\\"\\n',
            'items = [1, 2, 3]\\ninline = { k = \\"v\\", n = 42 }\\n',
            '[[t]]\\nn = 1\\n[[t]]\\nn = 2\\n',
            'a.b.c = \\"deep\\"\\n',
            'bad = [1, \\n',
            'empty = \\"\\"\\n',
        ])
        if doc.startswith('bad'):
            return f'builtins.tryEval (builtins.fromTOML "{doc}")'
        return f'builtins.fromTOML "{doc}"'
    if choice == "builtins_closure":
        start = rng.randint(1, 3)
        limit = rng.randint(4, 7)
        if rng.random() < 0.5:
            return (
                f'builtins.genericClosure {{ '
                f'startSet = [ {{ key = {start}; }} ]; '
                f'operator = item: if item.key < {limit} then [ {{ key = item.key + 1; }} {{ key = item.key; }} ] else []; }}'
            )
        return (
            f'builtins.genericClosure {{ '
            f'startSet = [ {{ key = "a"; n = {start}; }} ]; '
            f'operator = i: if i.key == "a" then [ {{ key = "b"; n = {limit}; }} ] '
            f'else if i.key == "b" then [ {{ key = "a"; n = 0; }} ] else []; }}'
        )
    if choice == "builtins_context":
        s = rng.choice(["hello", "store-item", ""])
        sp = fixtures["store_path"] if fixtures and fixtures.get("store_path") else None
        if sp:
            return (
                f'{{ g = builtins.getContext "{s}"; '
                f'hc = builtins.hasContext "{s}"; '
                f'uc = builtins.unsafeDiscardStringContext "{s}"; '
                f'ac = builtins.getContext (builtins.appendContext "{s}" {{ "{sp}" = {{ path = true; }}; }}); }}'
            )
        return (
            f'{{ g = builtins.getContext "{s}"; '
            f'hc = builtins.hasContext "{s}"; '
            f'uc = builtins.unsafeDiscardStringContext "{s}"; }}'
        )
    if choice == "builtins_hash_fs" and fixtures is not None:
        algo = rng.choice(["md5", "sha1", "sha256", "sha512"])
        src = rng.choice([fixtures["file"], fixtures["dir"], fixtures["link"]])
        fpath = fixtures["file"]
        b16_sha256 = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        return (
            f'{{ ft = builtins.readFileType "{src}"; '
            f'hf = builtins.hashFile "{algo}" "{fpath}"; '
            f'ch = builtins.convertHash {{ hash = "{b16_sha256}"; hashAlgo = "sha256"; toHashFormat = "{rng.choice(["nix32", "base64", "sri"])}"; }}; '
            f'tp = builtins.toString (builtins.toPath "{fpath}"); }}'
        )
    if choice == "builtins_constants":
        pos_expr = "let s = { a = 1; b = 2; }; in builtins.unsafeGetAttrPos \"a\" s"
        if rng.random() < 0.5:
            return (
                f'{{ lv = builtins.langVersion; '
                f't = builtins.true; f = builtins.false; n = builtins.null; '
                f'ib = builtins.isAttrs builtins.builtins; '
                f'pos = {pos_expr}; }}'
            )
        return f'let x = {rng.randint(1, 9)}; in {{ v = x; ok = builtins.true != builtins.false; nl = builtins.null == null; }}'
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
    ap.add_argument("--count", type=int, default=300)
    ap.add_argument("--seed", type=int, default=20261225)
    args = ap.parse_args()

    if shutil.which("nix") is None:
        print("note: nix not found on PATH; skipping differential fuzzer")
        return 0

    with tempfile.TemporaryDirectory(prefix="bnix-fuzz-") as td:
        fpath = os.path.join(td, "abc.txt")
        dpath = os.path.join(td, "sub")
        lpath = os.path.join(td, "lnk")
        mod_nix = os.path.join(td, "mod.nix")
        with open(fpath, "w", encoding="utf-8") as fh:
            fh.write("abc")
        with open(mod_nix, "w", encoding="utf-8") as fh:
            fh.write("x + y")
        os.mkdir(dpath)
        os.symlink(fpath, lpath)
        nix_exe = os.path.realpath(shutil.which("nix"))
        store_path = None
        if nix_exe.startswith("/nix/store/"):
            parts = nix_exe.split("/")
            if len(parts) >= 4:
                store_path = "/".join(parts[:4])
        fixtures = {"file": fpath, "dir": dpath, "link": lpath, "mod_nix": mod_nix, "store_path": store_path}

        rng = random.Random(args.seed)
        checked = 0
        for i in range(args.count):
            expr = gen_expr(rng, depth=2, fixtures=fixtures)
            ours_p = run_bin([args.eval_bin, "--expr", expr])
            nix_cmd = ["nix", "eval", "--impure", "--expr", expr] if td in expr else ["nix", "eval", "--expr", expr]
            nix_p = run_bin(nix_cmd)
            if ours_p.returncode != nix_p.returncode or ours_p.stdout != nix_p.stdout:
                print(f"DIFF FUZZ FAIL (seed={args.seed} case={i}): {expr}", file=sys.stderr)
                print(f"  ours rc={ours_p.returncode} out={ours_p.stdout!r} err={ours_p.stderr!r}", file=sys.stderr)
                print(f"  nix  rc={nix_p.returncode} out={nix_p.stdout!r} err={nix_p.stderr!r}", file=sys.stderr)
                return 1

            if ours_p.returncode == 0:
                ours_j = run_bin([args.eval_bin, "--json", "--expr", expr])
                nix_jcmd = ["nix", "eval", "--impure", "--json", "--expr", expr] if td in expr else ["nix", "eval", "--json", "--expr", expr]
                nix_j = run_bin(nix_jcmd)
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
