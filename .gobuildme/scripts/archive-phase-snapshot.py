#!/usr/bin/env python3
"""Capture a machine-readable phase snapshot after successful completion."""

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

from gobuildme_cli.harness.phase_snapshots import capture_phase_snapshot  # noqa: E402


def main() -> int:
    parser = argparse.ArgumentParser(description="Archive GoBuildMe phase snapshots")
    parser.add_argument("--feature-dir", required=True)
    parser.add_argument("--command", required=True)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    result = capture_phase_snapshot(feature_dir=Path(args.feature_dir), command_name=args.command)
    if args.json:
        print(json.dumps(result))
    else:
        print(f"{result.get('status', 'unknown')} {result.get('phase', '')}".strip())
    return 0 if result.get("status") in {"captured", "skipped"} else 1


if __name__ == "__main__":
    raise SystemExit(main())
