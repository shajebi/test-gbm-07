#!/usr/bin/env python3
"""Write and verify feature-local skill selection artifacts."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

_SCRIPT_DIR = Path(__file__).resolve().parent
if str(_SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPT_DIR))
from _gbm_script_bootstrap import bootstrap_runtime  # noqa: E402

bootstrap_runtime(__file__)


def _load_skill_selection_api():
    from gobuildme_cli.core.command_completion import verify_skill_selection_receipts
    from gobuildme_cli.core.skill_activation import compute_skill_selection
    from gobuildme_cli.core.skill_selection import write_skill_selection

    return verify_skill_selection_receipts, compute_skill_selection, write_skill_selection


def _resolve_feature_dir(repo_root: Path, value: str) -> Path:
    feature_dir = Path(value)
    if feature_dir.is_absolute():
        return feature_dir.resolve()
    return (repo_root / feature_dir).resolve()


def _parse_signal_flags(raw_flags: list[str]) -> dict[str, bool]:
    signals: dict[str, bool] = {}
    for item in raw_flags:
        if "=" not in item:
            raise ValueError(f"signal override must be name=true|false (got {item!r})")
        name, raw_value = item.split("=", 1)
        normalized_name = name.strip()
        normalized_value = raw_value.strip().lower()
        if normalized_value not in {"true", "false"}:
            raise ValueError(f"signal override value must be true or false (got {raw_value!r})")
        if normalized_name:
            signals[normalized_name] = normalized_value == "true"
    return signals


def _load_override_file(path_value: str) -> list[dict[str, Any]]:
    if not path_value:
        return []
    path = Path(path_value)
    if not path.is_file():
        raise FileNotFoundError(f"override file not found: {path}")
    payload = json.loads(path.read_text(encoding="utf-8"))
    if isinstance(payload, dict):
        raw = payload.get("overrides", [])
    else:
        raw = payload
    if not isinstance(raw, list):
        raise ValueError("override file must be a JSON array or an object with an overrides array")
    return [item for item in raw if isinstance(item, dict)]


def main() -> int:
    verify_skill_selection_receipts, compute_skill_selection, write_skill_selection = _load_skill_selection_api()
    parser = argparse.ArgumentParser(description="Write or verify GoBuildMe skill selection artifacts")
    sub = parser.add_subparsers(dest="cmd", required=True)

    write = sub.add_parser("write", help="Write a skill-selection artifact for a stage")
    write.add_argument("--feature-dir", required=True)
    write.add_argument("--stage", required=True)
    write.add_argument("--mode", required=True)
    write.add_argument("--persona", default="")
    write.add_argument("--signal", action="append", default=[], help="Override signal state, e.g. discovery_requested=true")
    write.add_argument("--override-file", default="")
    write.add_argument("--repo-root", default=".")
    write.add_argument("--json", action="store_true")

    verify = sub.add_parser("verify", help="Verify selection artifact against recorded receipts")
    verify.add_argument("--feature-dir", required=True)
    verify.add_argument("--stage", required=True)
    verify.add_argument("--mode", default="")
    verify.add_argument("--repo-root", default=".")
    verify.add_argument("--json", action="store_true")

    args = parser.parse_args()
    repo_root = Path(args.repo_root).resolve()
    feature_dir = _resolve_feature_dir(repo_root, args.feature_dir)

    if args.cmd == "write":
        signal_overrides = _parse_signal_flags(list(args.signal))
        overrides = _load_override_file(str(args.override_file))
        selection = compute_skill_selection(
            stage=args.stage,
            mode=args.mode,
            feature_dir=feature_dir,
            persona=str(args.persona).strip() or None,
            signal_overrides=signal_overrides,
            manual_overrides=overrides,
        )
        path = write_skill_selection(
            feature_dir=feature_dir,
            stage=args.stage,
            mode=args.mode,
            entries=selection.skills,
            signal_overrides=signal_overrides,
        )
        result = {"status": "PASS", "path": str(path), "selection": selection.to_dict()}
        if args.json:
            print(json.dumps(result))
        else:
            print(f"Wrote {path}")
        return 0

    result = verify_skill_selection_receipts(
        feature_dir=feature_dir,
        stage=args.stage,
        mode=str(args.mode).strip() or None,
    )
    if args.json:
        print(json.dumps(result))
    else:
        if result["status"] == "PASS":
            print(f"PASS {result['stage']} skill selection")
        else:
            print(f"FAIL {result['stage']} skill selection")
            for finding in result.get("findings", []):
                print(f"- {finding.get('skill') or 'selection'}: {finding.get('message')}")
        for warning in result.get("warnings", []):
            print(f"- warning {warning.get('skill') or 'selection'}: {warning.get('message')}")
    return 0 if result["status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
