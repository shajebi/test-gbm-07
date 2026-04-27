#!/usr/bin/env python3
"""Archive verify/review/push artifacts into local per-run history."""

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


def _load_archive_phase_run():
    from gobuildme_cli.harness.run_history import archive_phase_run

    return archive_phase_run


def main() -> int:
    archive_phase_run = _load_archive_phase_run()
    parser = argparse.ArgumentParser(description="Archive GoBuildMe late-phase history artifacts")
    parser.add_argument("--feature-dir", required=True)
    parser.add_argument("--command", required=True)
    parser.add_argument("--command-id", default="")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    result = archive_phase_run(
        feature_dir=Path(args.feature_dir),
        command_name=args.command,
        command_id=args.command_id,
    )

    if args.json:
        print(json.dumps(result))
    else:
        print(f"{result.get('status', 'unknown')} {result.get('phase', '')} {result.get('run_id', '')}".strip())
    return 0 if result.get("status") in {"archived", "skipped"} else 1


if __name__ == "__main__":
    raise SystemExit(main())
