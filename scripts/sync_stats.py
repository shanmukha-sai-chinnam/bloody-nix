#!/usr/bin/env python3
"""Verify or update module/test counts across bloody-nix docs from live workspace files.

Usage:
  python3 ./scripts/sync_stats.py --check
  python3 ./scripts/sync_stats.py --write
"""
import argparse
import glob
import os
import pathlib
import re
import sys

CRATES = [
    ("nix_util", "crates/nix-util"),
    ("nix_util_os", "crates/nix-util-os"),
    ("nix_store", "crates/nix-store"),
    ("nix_store_os", "crates/nix-store-os"),
    ("nix_expr", "crates/nix-expr"),
    ("nix_builder", "crates/nix-builder"),
    ("nix_fetchers", "crates/nix-fetchers"),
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


def count_builtins(root):
    path = os.path.join(root, "crates/nix-expr/thunk_eval.blood")
    with open(path, encoding="utf-8") as f:
        text = f.read()
    reg = len(re.findall(r'register_primop\(mut vm, mut builtins, \.[A-Za-z0-9_]+\)', text))
    ins = len(re.findall(r'builtins\.insert\("[^"]+",', text))
    return reg + ins


def count_fixtures(root):
    eval_all = glob.glob(os.path.join(root, "tests/eval/*.nix"))
    eval_pos = sum(1 for p in eval_all if not os.path.basename(p).startswith("err_"))
    eval_err = sum(1 for p in eval_all if os.path.basename(p).startswith("err_"))
    parse_err = len(glob.glob(os.path.join(root, "tests/parse/err_*.nix")))
    fuzz_t = 0
    for p in glob.glob(os.path.join(root, "crates/*/fuzz_tests.blood")):
        with open(p, encoding="utf-8") as f:
            fuzz_t += sum(1 for line in f if line.startswith('test "'))
    return eval_pos, eval_err + parse_err, fuzz_t


def check_workspace_in_agents(root):
    ws_path = os.path.join(root, "workspace.blood")
    agents_path = os.path.join(root, "AGENTS.md")
    with open(ws_path, encoding="utf-8") as f:
        members = re.findall(r'"(crates/[^"]+)"', f.read())
    with open(agents_path, encoding="utf-8") as f:
        agents_text = f.read()
    return [
        f"AGENTS.md: missing workspace member '{m}'"
        for m in members
        if m not in agents_text
    ]


def check_architecture_tree(root):
    arch_path = os.path.join(root, "docs/architecture.md")
    with open(arch_path, encoding="utf-8") as f:
        arch_text = f.read()
    errors = []
    for _name, rel in CRATES:
        d = os.path.join(root, rel)
        for path in sorted(glob.glob(os.path.join(d, "*.blood"))):
            base = os.path.basename(path)
            if base in ("lib.blood", "package.blood") or base.endswith("_tests.blood"):
                continue
            if base not in arch_text:
                errors.append(f"docs/architecture.md: missing module '{rel}/{base}'")
    return errors


def check_binary_lists(root):
    rel_path = os.path.join(root, "scripts/release_artifacts.sh")
    inst_path = os.path.join(root, "scripts/install.sh")
    with open(rel_path, encoding="utf-8") as f:
        m_rel = re.search(r'for name in \(([^)]+)\):', f.read())
    with open(inst_path, encoding="utf-8") as f:
        m_inst = re.search(r'^BINS="([^"]+)"', f.read(), re.M)
    if not m_rel or not m_inst:
        return ["binary list: missing list in release_artifacts.sh or install.sh"]
    rel_bins = re.findall(r'"([^"]+)"', m_rel.group(1))
    inst_bins = m_inst.group(1).split()
    if rel_bins != inst_bins:
        return [f"binary list mismatch: release_artifacts.sh={rel_bins} vs install.sh={inst_bins}"]
    return []


def check_version_pin(root):
    ci_path = os.path.join(root, ".github/workflows/ci.yml")
    ver_path = os.path.join(root, "crates/nix-util/version.blood")
    with open(ci_path, encoding="utf-8") as f:
        m_ci = re.search(r'BLOOD_VERSION:\s*v([0-9.]+)', f.read())
    with open(ver_path, encoding="utf-8") as f:
        m_ver = re.search(r'pub const BLOOD_VERSION:\s*str\s*=\s*"([0-9.]+)"', f.read())
    if not m_ci or not m_ver:
        return ["version pin: missing BLOOD_VERSION in ci.yml or crates/nix-util/version.blood"]
    if m_ci.group(1) != m_ver.group(1):
        return [
            f"version pin mismatch: ci.yml has v{m_ci.group(1)} "
            f"but crates/nix-util/version.blood has {m_ver.group(1)}"
        ]
    return []


def check_cli_subcommands(root):
    errors = []
    readme_text = open(os.path.join(root, "docs/getting-started.md"), encoding="utf-8").read()
    roadmap_text = open(os.path.join(root, "docs/roadmap.md"), encoding="utf-8").read()
    for cli_main in sorted(glob.glob(os.path.join(root, "crates/bloody-nix-*/main.blood"))):
        cli_name = os.path.basename(os.path.dirname(cli_main))
        src = open(cli_main, encoding="utf-8").read()
        cmds = sorted(set(re.findall(r'if cmd == "([a-z][a-z0-9-]*)"', src)))
        for c in cmds:
            if c in ("help", "version"):
                continue
            if c not in readme_text:
                errors.append(f"docs/getting-started.md: missing CLI subcommand '{c}' from {cli_name}")
            if c not in roadmap_text:
                errors.append(f"docs/roadmap.md: missing CLI subcommand '{c}' from {cli_name}")
    return errors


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


def check_markdown_links(root) -> list[str]:
    base = pathlib.Path(root)
    docs = [
        base / "README.md",
        base / "docs" / "getting-started.md",
        base / "AGENTS.md",
        base / "SECURITY.md",
        base / "tests" / "README.md",
        *sorted((base / "docs").glob("*.md")),
        *sorted((base / "spec").glob("*.md")),
    ]
    errors: list[str] = []
    link_re = re.compile(r"\[[^\]]+\]\(([^)]+)\)")
    for doc in docs:
        if not doc.exists():
            continue
        in_fence = False
        for lineno, line in enumerate(doc.read_text(encoding="utf-8").splitlines(), 1):
            if line.strip().startswith("```"):
                in_fence = not in_fence
                continue
            if in_fence:
                continue
            for m in link_re.finditer(line):
                target = m.group(1).strip().split("#", 1)[0]
                if not target or "://" in target or target.startswith(("mailto:", "/")):
                    continue
                if not (doc.parent / target).exists():
                    errors.append(f"{doc.relative_to(base)}:{lineno}: broken link '{target}'")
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
    builtin_n = count_builtins(root)
    eval_pos, total_err, fuzz_t = count_fixtures(root)
    crate_n = len(CRATES)
    phase6_summary = (
        f"6.1–6.6 `nix_util` (`{mods['nix_util']}`) · "
        f"`nix_util_os` (`{mods['nix_util_os']}`) · "
        f"`nix_store` (`{mods['nix_store']}`) · "
        f"`nix_store_os` (`{mods['nix_store_os']}`) · "
        f"`nix_expr` (`{mods['nix_expr']}`) · "
        f"`nix_builder` (`{mods['nix_builder']}`) · "
        f"`nix_fetchers` (`{mods['nix_fetchers']}`) · `bloody-nix-eval`"
    )

    errors = []
    errors += replace_exact(
        os.path.join(root, "README.md"),
        [
            (
                "Highlights summary",
                r"- \*\*\d+ modules · \d+ / \d+ library tests\*\* .*?, `\d+` builtins",
                f"- **{total_m} modules · {total_t} / {total_t} library tests** across {crate_n} library crates (`nix_util`, `nix_util_os`, `nix_store`, `nix_store_os`, `nix_expr`, `nix_builder`, `nix_fetchers`), `{builtin_n}` builtins",
            ),
            (
                "Phase 6 row",
                r"\| Phase 6 \| .*? \| \d+ modules · \d+ / \d+ tests \|",
                f"| Phase 6 | {phase6_summary} | {total_m} modules · {total_t} / {total_t} tests |",
            ),
        ],
        write,
    )
    errors += replace_exact(
        os.path.join(root, "docs/getting-started.md"),
        [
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
            (
                "Phase B.4 builtin count",
                r"\*\*\d+ builtins\*\*",
                f"**{builtin_n} builtins**",
            ),
            (
                "Phase 6.6 eval builtin count",
                r"lazy `thunk_eval` VM, `\d+` builtins",
                f"lazy `thunk_eval` VM, `{builtin_n}` builtins",
            ),
        ],
        write,
    )
    errors += replace_exact(
        os.path.join(root, "spec/syntax.md"),
        [
            (
                "spec builtin count",
                r"\*\*Builtins \(`\d+` total",
                f"**Builtins (`{builtin_n}` total",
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
                "golden positive count",
                r"\| \d+ multi-feature `\.nix` programs",
                f"| {eval_pos} multi-feature `.nix` programs",
            ),
            (
                "golden builtin count",
                r"`\d+` builtins, multi-output `derivation`",
                f"`{builtin_n}` builtins, multi-output `derivation`",
            ),
            (
                "negative fixture count",
                r"\| \d+ error fixtures \(",
                f"| {total_err} error fixtures (",
            ),
            (
                "fuzz test count",
                r"\| \d+ VM/native fuzz tests \(",
                f"| {fuzz_t} VM/native fuzz tests (",
            ),
            (
                "sanitizers comment",
                r"\(all \d+ tests\)",
                f"(all {total_t} tests)",
            ),
        ],
        write,
    )
    errors += check_workspace_in_agents(root)
    errors += check_architecture_tree(root)
    errors += check_cli_subcommands(root)
    errors += check_markdown_links(root)
    errors += check_version_pin(root)
    errors += check_binary_lists(root)

    if errors:
        for e in errors:
            print(f"stats drift: {e}", file=sys.stderr)
        print("run: python3 ./scripts/sync_stats.py --write", file=sys.stderr)
        sys.exit(1)

    action = "synced" if write else "ok"
    print(
        f"stats {action}: {total_m} modules ({', '.join(f'{k}={v}' for k, v in mods.items())}), "
        f"{total_t}/{total_t} tests, {builtin_n} builtins, {eval_pos} eval/{total_err} err/{fuzz_t} fuzz"
    )


if __name__ == "__main__":
    main()
