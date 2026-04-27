#!/usr/bin/env python3
"""Write the canonical setup marker for bootstrap/setup flows."""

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


def main() -> int:
    from gobuildme_cli.core.setup_marker import build_setup_marker_payload, write_setup_marker

    parser = argparse.ArgumentParser(description="Write the canonical GoBuildMe setup completion marker")
    parser.add_argument("--project-root", required=True)
    parser.add_argument("--producer", required=True)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    project_root = Path(args.project_root).resolve()
    path = write_setup_marker(project_root, producer=args.producer)
    payload = build_setup_marker_payload(project_root, producer=args.producer)

    if args.json:
        print(json.dumps({"path": str(path), "payload": payload}, indent=2))
    else:
        print(f"Wrote setup marker to {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
