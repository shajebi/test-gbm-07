#!/usr/bin/env python3
"""Materialize implementation runtime preflight evidence."""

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

from gobuildme_cli.core.runtime_preflight import build_runtime_preflight, write_runtime_preflight  # noqa: E402


def main() -> int:
    parser = argparse.ArgumentParser(description="Build or write implementation runtime preflight evidence")
    parser.add_argument("--feature-dir", required=True)
    parser.add_argument("--write-artifact", action="store_true")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    feature_dir = Path(args.feature_dir).resolve()
    payload = write_runtime_preflight(feature_dir) if args.write_artifact else build_runtime_preflight(feature_dir)
    if args.json:
        print(json.dumps(payload, indent=2))
    return 1 if payload.get("status") == "blocked" else 0


if __name__ == "__main__":
    raise SystemExit(main())
