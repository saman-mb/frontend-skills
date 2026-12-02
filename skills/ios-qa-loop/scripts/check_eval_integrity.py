#!/usr/bin/env python3
"""Fail when an existing eval was weakened, removed, or deleted.

Compare the working tree with a git base ref. The hash manifest must still
describe that locked set. --allow-golden-update is the human golden path and
the release gate does not pass it.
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
    parser.add_argument(
        "--allow-golden-update",
        action="store_true",
        help="Human only. Accept golden byte changes. Case files stay locked.",
    )
    parser.add_argument(
        "--write-manifest",
        action="store_true",
        help="Rewrite manifest.json to the lock this check expects, then check.",
    )
    args = parser.parse_args(argv)

    try:
        if args.write_manifest:
            qa_lib.write_manifest(
                args.root,
                args.base_ref,
                repo=args.repo,
                allow_golden=args.allow_golden_update,
            )
        failures = qa_lib.check_integrity(
            args.root,
            args.base_ref,
            repo=args.repo,
            allow_golden=args.allow_golden_update,
        )
    except qa_lib.IntegrityError as exc:
        print(f"integrity: {exc}", file=sys.stderr)
        return 2

    if args.allow_golden_update:
        print("integrity: golden update override is on; case files stay locked", file=sys.stderr)
    if failures:
        for item in failures:
            print(f"integrity: {item}", file=sys.stderr)
        return 1
    print("integrity ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
