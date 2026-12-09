#!/usr/bin/env python3
"""resolve-log-conflict.py — resolve an append-only log conflict mechanically.

`GOTCHAS.md`, `EFFICIENCY-PROPOSALS.md`, the module `AGENT.md` RUN LOGs and the
opencode skill/command RUN LOGs only ever append. When two branches append to
the same file, the merge conflict is therefore deterministic:

    keep the HEAD ("ours") block verbatim, then re-append the other
    ("theirs") block after it, separated by `---`.

That is what this script does. It refuses to touch a file outside the
append-only allow-list (use --force for a deliberate exception) and prints the
heading-count balance it used, so a dropped block is visible.

Usage:
    tools/resolve-log-conflict.py <file> [--dry-run] [--force] [--quiet]

Exit codes: 0 = resolved or no conflict; 1 = error; 3 = not allow-listed.
"""

import argparse
import os
import re
import sys
import tempfile
from pathlib import Path

ALLOW_PATTERNS = [
    r"^GOTCHAS\.md$",
    r"^EFFICIENCY-PROPOSALS\.md$",
    r"^AGENTS\.md$",
    r"^configurations/AGENT\.md$",
    r"^modules/AGENT\.md$",
    r"^modules/(?:[^/]+/)*AGENT\.md$",
    r"^modules/home/opencode/(?:skills|commands)/[^/]+\.md$",
]
ALLOW_RE = [re.compile(p) for p in ALLOW_PATTERNS]


def repo_root() -> Path:
    here = Path(__file__).resolve()
    for parent in here.parents:
        if (parent / ".git").exists():
            return parent
    return Path.cwd()


def is_allowed(path: Path, root: Path) -> bool:
    try:
        rel = path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return False
    return any(rx.match(rel) for rx in ALLOW_RE)


def count_headings(lines: list[str]) -> dict[str, int]:
    counts = {"##": 0, "###": 0}
    for line in lines:
        if line.startswith("## "):
            counts["##"] += 1
        elif line.startswith("### "):
            counts["###"] += 1
    return counts


def resolve(lines: list[str]) -> tuple[list[str], int]:
    out: list[str] = []
    conflicts = 0
    i = 0
    while i < len(lines):
        line = lines[i]
        if not line.startswith("<<<<<<<"):
            out.append(line)
            i += 1
            continue

        conflicts += 1
        ours: list[str] = []
        theirs: list[str] = []
        section = "ours"
        i += 1
        while i < len(lines):
            current = lines[i]
            if current.startswith("|||||||"):
                section = "base"
                i += 1
                continue
            if current.startswith("=======") and section in ("ours", "base"):
                section = "theirs"
                i += 1
                continue
            if current.startswith(">>>>>>>"):
                i += 1
                break
            if section == "ours":
                ours.append(current)
            elif section == "theirs":
                theirs.append(current)
            # base lines are discarded
            i += 1

        def trim_leading(block: list[str]) -> None:
            while block and not block[0].strip():
                block.pop(0)

        def trim_trailing(block: list[str]) -> None:
            while block and not block[-1].strip():
                block.pop()

        trim_trailing(ours)
        trim_leading(theirs)
        trim_trailing(theirs)

        # The shared separator may be inside the conflict on both sides, or
        # immediately before it (already in `out`). Keep exactly one.
        if ours and theirs and ours[0].strip() == "---" and theirs[0].strip() == "---":
            ours.pop(0)
            theirs.pop(0)
            trim_leading(ours)
            trim_leading(theirs)
        if out and out[-1].strip() == "---" and ours and ours[0].strip() == "---":
            ours.pop(0)
            trim_leading(ours)
        if ours and theirs and ours[-1].strip() == "---" and theirs[0].strip() == "---":
            theirs.pop(0)
            trim_leading(theirs)

        out.extend(ours)
        if ours and theirs:
            out.extend(["", "---", ""])
        out.extend(theirs)

    return out, conflicts


def self_test() -> int:
    cases = [
        (
            "basic append",
            ["# Log", "", "A", "<<<<<<< HEAD", "", "C ours", "", "=======", "", "C theirs", "", ">>>>>>> other"],
            ["# Log", "", "A", "", "C ours", "", "---", "", "C theirs"],
            1,
        ),
        (
            "shared separator",
            ["# Log", "---", "<<<<<<< HEAD", "---", "## New A", "=======", "---", "## New B", ">>>>>>> other"],
            ["# Log", "---", "## New A", "", "---", "", "## New B"],
            1,
        ),
        (
            "diff3 base dropped",
            ["top", "<<<<<<< HEAD", "ours", "||||||| base", "base", "=======", "theirs", ">>>>>>> other", "bottom"],
            ["top", "ours", "", "---", "", "theirs", "bottom"],
            1,
        ),
        ("no conflict", ["a", "b"], ["a", "b"], 0),
    ]
    failures = 0
    for name, source, expected, expected_conflicts in cases:
        actual, conflicts = resolve(source)
        if actual != expected or conflicts != expected_conflicts:
            failures += 1
            print(f"self-test FAIL: {name}")
            print(f"  expected: {expected!r} (conflicts {expected_conflicts})")
            print(f"  actual:   {actual!r} (conflicts {conflicts})")
    if failures:
        print(f"self-test: {failures} failure(s)")
        return 1
    print(f"self-test: {len(cases)} passed")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Resolve an append-only log conflict (keep HEAD, re-append the other block)."
    )
    parser.add_argument("file", nargs="?", help="conflicted file (must be on the append-only allow-list)")
    parser.add_argument("--self-test", action="store_true", help="run the built-in regression cases")
    parser.add_argument("--dry-run", action="store_true", help="print the result, do not write")
    parser.add_argument("--force", action="store_true", help="bypass the allow-list (deliberate exceptions only)")
    parser.add_argument("--quiet", action="store_true", help="suppress the success summary")
    args = parser.parse_args()

    if args.self_test:
        return self_test()
    if not args.file:
        parser.error("a file is required unless --self-test is used")

    path = Path(args.file)
    if not path.is_file():
        print(f"resolve-log-conflict: not a file: {path}", file=sys.stderr)
        return 1

    root = repo_root()
    if not args.force and not is_allowed(path, root):
        print(
            "resolve-log-conflict: refusing to resolve a non-append-only file.\n"
            "  This recipe is only correct for logs that append at the end.\n"
            "  For a .nix or other code file, resolve it like code (or pass --force).",
            file=sys.stderr,
        )
        return 3

    original = path.read_text(errors="surrogateescape").splitlines()
    resolved, conflicts = resolve(original)

    if conflicts == 0:
        if not args.quiet:
            print(f"{path}: no conflict markers")
        return 0

    before = count_headings(original)
    after = count_headings(resolved)

    if args.dry_run:
        print("\n".join(resolved))
    else:
        fd, tmp = tempfile.mkstemp(dir=str(path.parent), prefix=f".{path.name}.", suffix=".tmp")
        try:
            with os.fdopen(fd, "w", errors="surrogateescape") as handle:
                handle.write("\n".join(resolved) + "\n")
            os.replace(tmp, path)
        except BaseException:
            Path(tmp).unlink(missing_ok=True)
            raise

    if not args.quiet:
        action = "would resolve" if args.dry_run else "resolved"
        print(
            f"{path}: {action} {conflicts} conflict(s); "
            f"headings ## {before['##']}->{after['##']}, "
            f"### {before['###']}->{after['###']}"
        )
        print("next: inspect the diff, then `git add` the file and continue the rebase/merge.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
