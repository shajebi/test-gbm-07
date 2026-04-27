#!/usr/bin/env python3
"""Validate that a command which claims success left the expected artifacts."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

_SCRIPT_DIR = Path(__file__).resolve().parent
if str(_SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPT_DIR))
from _gbm_script_bootstrap import bootstrap_runtime  # noqa: E402

bootstrap_runtime(__file__)


def _load_validate_command_completion():
    from gobuildme_cli.core.command_completion import validate_command_completion

    return validate_command_completion


def _resolve_feature_dir(repo_root: Path, value: str) -> Path:
    feature_dir = Path(value)
    if feature_dir.is_absolute():
        return feature_dir.resolve()
    return (repo_root / feature_dir).resolve()


def main() -> int:
    validate_command_completion = _load_validate_command_completion()
    parser = argparse.ArgumentParser(description="Validate GoBuildMe command completion artifacts")
    parser.add_argument("--feature-dir", required=True)
    parser.add_argument("--command", required=True)
    parser.add_argument("--repo-root", default=".")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    repo_root = Path(args.repo_root).resolve()
    feature_dir = _resolve_feature_dir(repo_root, args.feature_dir)
    result = validate_command_completion(feature_dir=feature_dir, command_name=args.command)

    if args.json:
        print(json.dumps(result))
    else:
        print(f"{result['status']} {result['command']} completion")
        for finding in result["findings"]:
            message = finding.get("message", "validation failure")
            print(f"- {message}")
            if finding.get("error_path"):
                print(f"  error_path: {finding['error_path']}")
            if finding.get("schema_ref"):
                print(f"  schema_ref: {finding['schema_ref']}")
            if finding.get("next_action"):
                print(f"  next_action: {finding['next_action']}")
    return 0 if result["status"] in {"PASS", "WARN"} else 1


if __name__ == "__main__":
    sys.exit(main())
