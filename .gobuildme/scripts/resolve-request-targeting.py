#!/usr/bin/env python3
"""Resolve request-phase repo acquisition and canonical targeting artifacts."""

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


def _load_auto_resolve_request_targeting():
    from gobuildme_cli.core.request_targeting import auto_resolve_request_targeting

    return auto_resolve_request_targeting


def main() -> int:
    auto_resolve_request_targeting = _load_auto_resolve_request_targeting()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--feature-dir", required=True)
    parser.add_argument("--scan-depth", type=int, default=3)
    parser.add_argument("--clone-depth", type=int, default=1)
    parser.add_argument("--no-init-new", action="store_true")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    try:
        payload = auto_resolve_request_targeting(
            feature_dir=Path(args.feature_dir),
            scan_depth=args.scan_depth,
            clone_depth=args.clone_depth,
            initialize_new=not args.no_init_new,
        )
    except Exception as exc:
        if args.json:
            print(json.dumps({"status": "error", "message": str(exc)}))
        else:
            print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    if args.json:
        print(json.dumps(payload))
    elif payload.get("status") == "resolved":
        print(f"Resolved request targeting under {payload['workspace_root']}: {', '.join(payload.get('targets', []))}")
    else:
        print(f"Skipped request targeting: {payload.get('reason', 'no-op')}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
