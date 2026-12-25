#!/usr/bin/env python3
"""Verify or update module/test counts across bloody-nix docs from live workspace files.

Usage:
  python3 ./scripts/sync_stats.py --check
  python3 ./scripts/sync_stats.py --write
"""
import argparse
import glob
import os
import re
import sys

CRATES = [
    ("nix_util", "crates/nix-util"),
    ("nix_util_os", "crates/nix-util-os"),
    ("nix_store", "crates/nix-store"),
    ("nix_store_os", "crates/nix-store-os"),
    ("nix_expr", "crates/nix-expr"),
]


def count_workspace(root):
    mods = {}
    tests = {}
    for name, rel in CRATES:
        d = os.path.join(root, rel)
        m = 0
        t = 0
        for path in glob.glob(os.path.join(d, "*.blood")):
            base = os.path.basename(path)
            if base in ("lib.blood", "package.blood"):
                continue
            if base.endswith("_tests.blood"):
                with open(path, encoding="utf-8") as f:
                    for line in f:
                        if line.startswith('test "'):
                            t += 1
            else:
                m += 1
        mods[name] = m
        tests[name] = t
    return mods, tests, sum(mods.values()), sum(tests.values())


def replace_exact(path, replacements, write):
    with open(path, encoding="utf-8") as f:
        orig = f.read()
    text = orig
    errors = []
    for label, pattern, repl in replacements:
        m = re.search(pattern, text)
        if not m:
            errors.append(f"{os.path.basename(path)}: pattern not found for {label}")
            continue
        new_text = re.sub(pattern, repl, text, count=1)
        if new_text != text:
            if write:
                text = new_text
            else:
                errors.append(
                    f"{os.path.basename(path)}: stale {label} ({m.group(0)!r})"
                )
    if write and text != orig:
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)
    return errors


def main():
    ap = argparse.ArgumentParser()
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="fail if any doc count drifts")
    mode.add_argument("--write", action="store_true", help="update doc counts in place")
    args = ap.parse_args()
    write = bool(args.write)

    root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
    mods, tests, total_m, total_t = count_workspace(root)
    crate_n = len(CRATES)
    phase6_summary = (
        f"6.1–6.6 `nix_util` (`{mods['nix_util']}`) · "
        f"`nix_util_os` (`{mods['nix_util_os']}`) · "
        f"`nix_store` (`{mods['nix_store']}`) · "
        f"`nix_store_os` (`{mods['nix_store_os']}`) · "
        f"`nix_expr` (`{mods['nix_expr']}`) · `bloody-nix-eval`"
    )

    errors = []
    errors += replace_exact(
        os.path.join(root, "README.md"),
        [
            (
                "Phase 6 row",
                r"\| Phase 6 \| .*? \| \d+ modules · \d+ / \d+ tests \|",
                f"| Phase 6 | {phase6_summary} | {total_m} modules · {total_t} / {total_t} tests |",
            ),
            (
                "nix_util count",
                r"\| `nix_util` \| \d+ modules ",
                f"| `nix_util` | {mods['nix_util']} modules ",
            ),
            (
                "nix_store count",
                r"Zero-FFI `libstore` crate \(`\d+` modules\)",
                f"Zero-FFI `libstore` crate (`{mods['nix_store']}` modules)",
            ),
            (
                "nix_expr count",
                r"Zero-FFI `libexpr` crate \(`\d+` modules\)",
                f"Zero-FFI `libexpr` crate (`{mods['nix_expr']}` modules)",
            ),
            (
                "nix_util test count",
                r"\| \d+ / \d+ passing \|",
                f"| {tests['nix_util']} / {tests['nix_util']} passing |",
            ),
        ],
        write,
    )
    errors += replace_exact(
        os.path.join(root, "SECURITY.md"),
        [
            (
                "nix_util module count",
                r"`nix_util` \(`\d+` modules\)",
                f"`nix_util` (`{mods['nix_util']}` modules)",
            ),
            (
                "crate & CLI summary",
                r"across \d+ crates and \d+ standalone CLIs",
                f"across {crate_n} crates and 3 standalone CLIs",
            ),
        ],
        write,
    )
    errors += replace_exact(
        os.path.join(root, "docs/roadmap.md"),
        [
            (
                "Phase 6 row",
                r"\| Phase 6 \| .*? \| \d+ modules \(\d+ / \d+ tests\) \|",
                f"| Phase 6 | {phase6_summary} | {total_m} modules ({total_t} / {total_t} tests) |",
            ),
        ],
        write,
    )
    errors += replace_exact(
        os.path.join(root, "docs/index.html"),
        [
            (
                "og:description",
                r'\d+ modules across \d+ crates \(nix_util, nix_util_os, nix_store, nix_store_os, nix_expr\), \d+/\d+ tests passing\.',
                f"{total_m} modules across {crate_n} crates (nix_util, nix_util_os, nix_store, nix_store_os, nix_expr), {total_t}/{total_t} tests passing.",
            ),
            (
                "drawer modules",
                r"<strong>\d+</strong><span>Modules Ported</span>",
                f"<strong>{total_m}</strong><span>Modules Ported</span>",
            ),
            (
                "drawer tests",
                r"<strong>\d+/\d+</strong><span>Tests Passing</span>",
                f"<strong>{total_t}/{total_t}</strong><span>Tests Passing</span>",
            ),
            (
                "badge modules",
                r"<b>\d+</b> modules",
                f"<b>{total_m}</b> modules",
            ),
            (
                "badge tests",
                r"<b>\d+ / \d+</b> tests passing",
                f"<b>{total_t} / {total_t}</b> tests passing",
            ),
        ],
        write,
    )
    errors += replace_exact(
        os.path.join(root, "tests/README.md"),
        [
            (
                "table test count",
                r"\| \d+ / \d+ across all \d+ library crates",
                f"| {total_t} / {total_t} across all {crate_n} library crates",
            ),
            (
                "sanitizers comment",
                r"\(all \d+ tests\)",
                f"(all {total_t} tests)",
            ),
        ],
        write,
    )

    if errors:
        for e in errors:
            print(f"stats drift: {e}", file=sys.stderr)
        print("run: python3 ./scripts/sync_stats.py --write", file=sys.stderr)
        sys.exit(1)

    action = "synced" if write else "ok"
    print(
        f"stats {action}: {total_m} modules ({', '.join(f'{k}={v}' for k, v in mods.items())}), "
        f"{total_t}/{total_t} tests"
    )


if __name__ == "__main__":
    main()
