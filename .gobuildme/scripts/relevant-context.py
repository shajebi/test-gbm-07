#!/usr/bin/env python3
"""Write and promote feature-relevant context artifacts."""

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


def _load_relevant_context_api():
    from gobuildme_cli.core.relevant_context import (
        build_relevant_context_from_paths,
        current_relevant_context_inputs,
        promote_relevant_lessons_to_matrix,
        read_relevant_context,
        render_relevant_context_lines,
        sync_relevant_context_spec_file,
        validate_relevant_context_artifact,
        write_relevant_context,
    )

    return {
        "build_relevant_context_from_paths": build_relevant_context_from_paths,
        "current_relevant_context_inputs": current_relevant_context_inputs,
        "promote_relevant_lessons_to_matrix": promote_relevant_lessons_to_matrix,
        "read_relevant_context": read_relevant_context,
        "render_relevant_context_lines": render_relevant_context_lines,
        "sync_relevant_context_spec_file": sync_relevant_context_spec_file,
        "validate_relevant_context_artifact": validate_relevant_context_artifact,
        "write_relevant_context": write_relevant_context,
    }


def _load_json_file(path_value: str) -> dict[str, Any]:
    path = Path(path_value)
    payload = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(payload, dict):
        raise ValueError(f"JSON at {path} must be an object")
    return payload


def _resolve_feature_dir(value: str) -> Path:
    feature_dir = Path(value)
    return feature_dir.resolve()


def _print_result(payload: dict[str, Any], *, as_json: bool) -> None:
    if as_json:
        print(json.dumps(payload))
        return
    status = payload.get("status", "PASS")
    print(f"{status} {payload.get('path', '')}".strip())
    for error in payload.get("errors", []):
        print(f"- error: {error}")
    for warning in payload.get("warnings", []):
        print(f"- warning: {warning}")
    for line in payload.get("section_lines", []):
        print(line)


def main() -> int:
    api = _load_relevant_context_api()
    build_relevant_context_from_paths = api["build_relevant_context_from_paths"]
    current_relevant_context_inputs = api["current_relevant_context_inputs"]
    promote_relevant_lessons_to_matrix = api["promote_relevant_lessons_to_matrix"]
    read_relevant_context = api["read_relevant_context"]
    render_relevant_context_lines = api["render_relevant_context_lines"]
    sync_relevant_context_spec_file = api["sync_relevant_context_spec_file"]
    validate_relevant_context_artifact = api["validate_relevant_context_artifact"]
    write_relevant_context = api["write_relevant_context"]
    parser = argparse.ArgumentParser(description="Write GoBuildMe relevant-context artifacts")
    sub = parser.add_subparsers(dest="cmd", required=True)

    write = sub.add_parser("write", help="Normalize and write validation/relevant-context.json")
    write.add_argument("--feature-dir", required=True)
    write.add_argument("--generated-by", required=True)
    write.add_argument("--input-file", required=True)
    write.add_argument("--manifest-path", default="")
    write.add_argument("--constitution-path", default="")
    write.add_argument("--json", action="store_true")

    validate = sub.add_parser("validate", help="Validate an existing relevant-context artifact")
    validate.add_argument("--feature-dir", required=True)
    validate.add_argument("--generated-by", action="append", default=[])
    validate.add_argument("--manifest-path", default="")
    validate.add_argument("--constitution-path", default="")
    validate.add_argument("--json", action="store_true")

    render = sub.add_parser("render", help="Render spec-ready Relevant Context bullets from an existing artifact")
    render.add_argument("--feature-dir", required=True)
    render.add_argument("--json", action="store_true")

    promote = sub.add_parser("promote", help="Promote lesson proof obligations into verification-matrix.json")
    promote.add_argument("--feature-dir", required=True)
    promote.add_argument("--matrix-file", required=True)
    promote.add_argument("--json", action="store_true")

    args = parser.parse_args()

    if args.cmd == "write":
        feature_dir = _resolve_feature_dir(args.feature_dir)
        draft_payload = _load_json_file(args.input_file)
        manifest_path = Path(args.manifest_path).resolve() if args.manifest_path else None
        constitution_path = Path(args.constitution_path).resolve() if args.constitution_path else None
        payload = build_relevant_context_from_paths(
            feature_dir=feature_dir,
            generated_by=str(args.generated_by).strip(),
            draft_payload=draft_payload,
            manifest_path=manifest_path,
            constitution_path=constitution_path,
        )
        validation = validate_relevant_context_artifact(payload)
        if validation["status"] == "FAIL":
            result = {
                "status": "FAIL",
                "errors": validation["errors"],
                "warnings": validation["warnings"],
            }
            _print_result(result, as_json=bool(args.json))
            return 1
        path = write_relevant_context(feature_dir, payload)
        spec_path = sync_relevant_context_spec_file(feature_dir, payload)
        result = {
            "status": validation["status"],
            "path": str(path),
            "spec_path": str(spec_path) if spec_path is not None else "",
            "warnings": validation["warnings"],
            "section_lines": render_relevant_context_lines(payload),
        }
        _print_result(result, as_json=bool(args.json))
        return 0

    if args.cmd == "validate":
        feature_dir = _resolve_feature_dir(args.feature_dir)
        payload = read_relevant_context(feature_dir)
        manifest_path = Path(args.manifest_path).resolve() if args.manifest_path else None
        constitution_path = Path(args.constitution_path).resolve() if args.constitution_path else None
        validation = validate_relevant_context_artifact(
            payload,
            allowed_generators={str(item).strip() for item in args.generated_by if str(item).strip()} or None,
            current_inputs=current_relevant_context_inputs(
                manifest_path=manifest_path,
                constitution_path=constitution_path,
            ),
        )
        result = {
            "status": validation["status"],
            "path": str(feature_dir / "validation" / "relevant-context.json"),
            "errors": validation["errors"],
            "warnings": validation["warnings"],
            "section_lines": render_relevant_context_lines(payload),
        }
        _print_result(result, as_json=bool(args.json))
        return 0 if validation["status"] != "FAIL" else 1

    if args.cmd == "render":
        feature_dir = _resolve_feature_dir(args.feature_dir)
        payload = read_relevant_context(feature_dir)
        if payload is None:
            result = {
                "status": "FAIL",
                "errors": ["validation/relevant-context.json is missing or unreadable"],
                "warnings": [],
            }
            _print_result(result, as_json=bool(args.json))
            return 1
        result = {
            "status": "PASS",
            "path": str(feature_dir / "validation" / "relevant-context.json"),
            "section_lines": render_relevant_context_lines(payload),
        }
        _print_result(result, as_json=bool(args.json))
        return 0

    feature_dir = _resolve_feature_dir(args.feature_dir)
    payload = read_relevant_context(feature_dir)
    if payload is None:
        result = {"status": "FAIL", "errors": ["validation/relevant-context.json is missing or unreadable"], "warnings": []}
        _print_result(result, as_json=bool(args.json))
        return 1
    matrix_file = Path(args.matrix_file).resolve()
    if not matrix_file.is_file():
        result = {"status": "FAIL", "errors": [f"{matrix_file} is missing"], "warnings": []}
        _print_result(result, as_json=bool(args.json))
        return 1
    matrix_payload = _load_json_file(str(matrix_file))
    updated, added = promote_relevant_lessons_to_matrix(payload, matrix_payload)
    matrix_file.write_text(json.dumps(updated, indent=2) + "\n", encoding="utf-8")
    result = {
        "status": "PASS",
        "path": str(matrix_file),
        "added_items": [item.get("id") for item in added],
        "added_count": len(added),
    }
    _print_result(result, as_json=bool(args.json))
    return 0


if __name__ == "__main__":
    sys.exit(main())
