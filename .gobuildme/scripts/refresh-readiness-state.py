#!/usr/bin/env python3
"""Refresh stage-checker and readiness summaries after command execution."""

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


def _load_refresh_readiness_state():
    from gobuildme_cli.harness.workflow_readiness import refresh_readiness_state

    return refresh_readiness_state


def main() -> int:
    refresh_readiness_state = _load_refresh_readiness_state()
    parser = argparse.ArgumentParser(description="Refresh GoBuildMe readiness summaries")
    parser.add_argument("--command", required=True)
    parser.add_argument("--status", required=True)
    parser.add_argument("--feature-dir", required=True)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    result = refresh_readiness_state(
        command_name=args.command,
        command_status=args.status,
        feature_dir=Path(args.feature_dir),
    )

    if args.json:
        print(json.dumps(result))
    else:
        print("ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
