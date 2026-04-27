#!/usr/bin/env python3
"""Inspect or execute the manifest-backed test runner contract."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from gobuildme_cli.core.test_runner_contract import execute_test_runner_contract
from gobuildme_cli.core.test_runner_contract import load_test_runner_contract


def _manifest_default() -> Path:
    return Path.cwd() / ".gobuildme" / "manifest.json"


def main() -> int:
    parser = argparse.ArgumentParser(description="Read or execute the manifest-backed test runner contract.")
    parser.add_argument("--manifest", type=Path, default=_manifest_default())
    parser.add_argument("--kind", choices=("full", "scoped", "coverage"), default="full")
    parser.add_argument("--path", dest="paths", action="append", default=[], help="Optional scoped test path.")
    parser.add_argument("--json", action="store_true", help="Emit machine-readable JSON.")
    parser.add_argument("--execute", action="store_true", help="Execute the resolved command.")
    args = parser.parse_args()

    contract = load_test_runner_contract(args.manifest)
    if contract is None:
        if args.json:
            print(json.dumps({"configured": False}))
        return 3

    command = list(contract.command_for(kind=args.kind, scope_paths=args.paths))
    if not command:
        payload = {
            "configured": True,
            "runner": contract.runner,
            "kind": args.kind,
            "command": [],
            "error": f"missing_{args.kind}_command",
        }
        if args.json:
            print(json.dumps(payload))
        return 4

    payload = {
        "configured": True,
        "runner": contract.runner,
        "kind": args.kind,
        "command": command,
    }

    if not args.execute:
        if args.json:
            print(json.dumps(payload))
        else:
            print(" ".join(command))
        return 0

    result = execute_test_runner_contract(
        contract,
        kind=args.kind,
        scope_paths=args.paths,
        cwd=args.manifest.resolve().parents[1],
    )
    payload["exit_code"] = int(result.returncode)
    if args.json:
        print(json.dumps(payload))
    return int(result.returncode)


if __name__ == "__main__":
    raise SystemExit(main())
