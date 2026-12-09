#!/usr/bin/env python3
"""nixtest-filter.py — turn "run only these suites" into a nixtest -s regex.

nixtest has no positive suite filter, only `-s/--skip <regex>` matched against
*test* names. This helper reads the generated tests JSON (flake output
`.#nixtests`) and emits the escaped alternation of every test name outside the
requested suites, so `just nixtest-only <suite>` runs one suite without a full
14-test sweep.

Usage:
    nixtest-filter.py <tests.json> [suite ...]
    nixtest-filter.py --list <tests.json>

Exit 2 for an unknown suite (prints the available ones).
"""

import json
import re
import sys


def load(path: str) -> list[dict]:
    with open(path) as handle:
        data = json.load(handle)
    if not isinstance(data, list):
        raise SystemExit(f"unexpected tests JSON shape: {type(data).__name__}")
    return data


def main() -> int:
    args = sys.argv[1:]
    if not args:
        print(__doc__.strip(), file=sys.stderr)
        return 2

    if args[0] == "--list":
        for suite in load(args[1]):
            print(suite["name"])
        return 0

    path, wanted_arg = args[0], args[1:]
    suites = load(path)
    available = {suite["name"] for suite in suites}
    wanted = set(wanted_arg)
    missing = wanted - available
    if missing:
        print(
            f"unknown suite(s): {', '.join(sorted(missing))}\n"
            f"available: {', '.join(sorted(available))}",
            file=sys.stderr,
        )
        return 2

    names = {
        test["name"]
        for suite in suites
        if suite["name"] not in wanted
        for test in suite.get("tests", [])
    }
    print("|".join(re.escape(name) for name in sorted(names)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
