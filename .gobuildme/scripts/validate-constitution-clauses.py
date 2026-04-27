#!/usr/bin/env python3
"""Emit a machine-readable constitution clause review for /gbm.verify."""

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


def _load_build_constitution_clause_review():
    from gobuildme_cli.core.constitution_clauses import build_constitution_clause_review

    return build_constitution_clause_review


def main(argv: list[str] | None = None) -> int:
    build_constitution_clause_review = _load_build_constitution_clause_review()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--feature-dir", required=True, help="Feature directory containing validation artifacts")
    parser.add_argument("--json", action="store_true", help="Emit JSON output")
    args = parser.parse_args(argv)

    feature_dir = Path(args.feature_dir).resolve()
    if not feature_dir.is_dir():
        print("ERROR: Cannot resolve feature directory", file=sys.stderr)
        return 1

    try:
        payload = build_constitution_clause_review(feature_dir)
    except Exception as exc:
        payload = {
            "schema_version": 1,
            "command": "/gbm.verify",
            "feature": feature_dir.name,
            "status": "failed",
            "counts": {"passed": 0, "warnings": 0, "failed": 1, "not_applicable": 0, "pending_manual": 0},
            "results": [
                {
                    "clause_id": "__constitution_clause_review__",
                    "principle_id": "__constitution_clause_review__",
                    "status": "failed",
                    "verification_mode": "deterministic",
                    "enforcement": "block",
                    "summary": f"Clause review generation failed: {exc}",
                    "evidence": [],
                    "remediation_phase": "implement",
                }
            ],
        }

    if args.json:
        print(json.dumps(payload))
    else:
        print(f"Constitution clause review: {payload.get('status', 'failed')}")
        counts = payload.get("counts") or {}
        print(
            "Counts: "
            f"passed={counts.get('passed', 0)} "
            f"warnings={counts.get('warnings', 0)} "
            f"failed={counts.get('failed', 0)} "
            f"pending_manual={counts.get('pending_manual', 0)}"
        )

    return 1 if str(payload.get("status", "")).strip().lower() == "failed" else 0


if __name__ == "__main__":
    raise SystemExit(main())
