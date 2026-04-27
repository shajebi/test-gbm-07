#!/usr/bin/env python3
"""Sync project dev-environment policy from feature decisions and artifacts."""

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


def _load_sync_dev_environment():
    from gobuildme_cli.core.dev_environment_sync import sync_dev_environment

    return sync_dev_environment


def main() -> int:
    sync_dev_environment = _load_sync_dev_environment()
    parser = argparse.ArgumentParser(description="Sync .gobuildme/policies/dev-environment.md from feature artifacts")
    parser.add_argument("--feature-dir", required=True, help="Feature directory containing decisions.md/request.md/spec.md")
    parser.add_argument("--source-phase", default="", help="Phase invoking the sync (request/specify/clarify/plan)")
    parser.add_argument("--repo-root", default=".", help="Repository root (defaults to current directory)")
    parser.add_argument("--json", action="store_true", help="Emit result as JSON")
    args = parser.parse_args()

    repo_root = Path(args.repo_root).resolve()
    feature_dir = Path(args.feature_dir)
    if not feature_dir.is_absolute():
        feature_dir = (repo_root / feature_dir).resolve()

    result = sync_dev_environment(repo_root=repo_root, feature_dir=feature_dir, source_phase=args.source_phase)
    if args.json:
        print(json.dumps(result))
    elif result.get("updated"):
        print(f"Updated {result['path']}")
    else:
        print(f"Skipped: {result.get('reason', 'unknown')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
