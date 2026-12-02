#!/usr/bin/env python3
"""Fail when an existing eval was weakened, removed, or deleted.

Compare the working tree with a git base ref. Existing manifest digests stay
immutable. A new case file may add one digest. Golden bytes stay on the base
ref. There is no flag that relaxes either rule.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import qa_lib


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Check eval files against a base ref.")
    parser.add_argument("--root", required=True, type=Path, help="App qa directory")
    parser.add_argument("--base-ref", required=True, help="Git ref the eval set is locked to")
    parser.add_argument("--repo", type=Path, help="Git working tree, if it is not the qa root's repo")
    args = parser.parse_args(argv)

    try:
        failures = qa_lib.check_integrity(args.root, args.base_ref, repo=args.repo)
    except qa_lib.IntegrityError as exc:
        print(f"integrity: {exc}", file=sys.stderr)
        return 2

    if failures:
        for item in failures:
            print(f"integrity: {item}", file=sys.stderr)
        return 1
    print("integrity ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
