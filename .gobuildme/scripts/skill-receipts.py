#!/usr/bin/env python3
"""Write and verify feature-local skill execution receipts."""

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


def _load_skill_receipts_api():
    from gobuildme_cli.core.skill_receipts import verify_skill_receipts, write_skill_receipt

    return verify_skill_receipts, write_skill_receipt


def _resolve_feature_dir(repo_root: Path, value: str) -> Path:
    feature_dir = Path(value)
    if feature_dir.is_absolute():
        return feature_dir.resolve()
    return (repo_root / feature_dir).resolve()


_REQUIRED_ARG_MODES = {"required", "recommended", "conditional", "optional", "reference"}


def _resolve_required_and_mode(required_arg: str, mode_policy_arg: str) -> tuple[bool, str]:
    required_value = str(required_arg or "").strip().lower()
    mode_policy = str(mode_policy_arg or "").strip().lower()

    if required_value in {"true", "false"}:
        if not mode_policy:
            raise ValueError("--mode-policy is required when --required uses boolean form")
        if mode_policy not in _REQUIRED_ARG_MODES:
            raise ValueError(f"Unsupported --mode-policy value: {mode_policy_arg}")
        if required_value == "true" and mode_policy != "required":
            raise ValueError("--required true requires --mode-policy required")
        if required_value == "false" and mode_policy == "required":
            raise ValueError("--required false conflicts with --mode-policy required")
        return required_value == "true", mode_policy

    if required_value not in _REQUIRED_ARG_MODES:
        raise ValueError(f"Unsupported --required value: {required_arg}")

    if mode_policy and mode_policy != required_value:
        raise ValueError(f"--required {required_arg} conflicts with --mode-policy {mode_policy_arg}")

    return required_value == "required", required_value


def main() -> int:
    verify_skill_receipts, write_skill_receipt = _load_skill_receipts_api()
    parser = argparse.ArgumentParser(description="Write or verify GoBuildMe skill execution receipts")
    sub = parser.add_subparsers(dest="cmd", required=True)

    write = sub.add_parser("write", help="Write or update a skill receipt entry")
    write.add_argument("--feature-dir", required=True)
    write.add_argument("--command", required=True)
    write.add_argument("--phase", required=True)
    write.add_argument("--skill", required=True)
    write.add_argument("--required", choices=["true", "false", "required", "recommended", "conditional", "optional", "reference"], required=True)
    write.add_argument("--mode-policy", default="")
    write.add_argument("--invocation-method", choices=["SkillTool", "PathFallback", "Skipped"], required=True)
    write.add_argument("--status", required=True)
    write.add_argument("--summary", default="")
    write.add_argument("--artifact", action="append", default=[])
    write.add_argument("--error", default="")
    write.add_argument("--applicability", choices=["not_applicable", "not_needed"], default="")
    write.add_argument("--applicability-reason", default="")
    write.add_argument("--repo-root", default=".")
    write.add_argument("--json", action="store_true")

    verify = sub.add_parser("verify", help="Verify expected receipt entries")
    verify.add_argument("--feature-dir", required=True)
    verify.add_argument("--command", required=True)
    verify.add_argument("--required-skill", action="append", default=[])
    verify.add_argument("--recommended-skill", action="append", default=[])
    verify.add_argument("--allow-not-needed-required", action="append", default=[])
    verify.add_argument("--require-artifacts-for-ran", action="store_true")
    verify.add_argument("--require-provenance-for-ran", action="store_true")
    verify.add_argument("--strict-recommended", action="store_true")
    verify.add_argument("--repo-root", default=".")
    verify.add_argument("--json", action="store_true")

    args = parser.parse_args()
    repo_root = Path(args.repo_root).resolve()
    feature_dir = _resolve_feature_dir(repo_root, args.feature_dir)

    if args.cmd == "write":
        try:
            required, mode_policy = _resolve_required_and_mode(args.required, args.mode_policy)
        except ValueError as exc:
            parser.error(str(exc))
        result = write_skill_receipt(
            feature_dir=feature_dir,
            command_name=args.command,
            phase=args.phase,
            skill=args.skill,
            required=required,
            mode_policy=mode_policy,
            invocation_method=args.invocation_method,
            status=args.status,
            summary=args.summary,
            artifact_paths=list(args.artifact),
            error=args.error,
            applicability=(
                {"decision": args.applicability, "reason": args.applicability_reason}
                if args.applicability and args.applicability_reason
                else None
            ),
        )
        if args.json:
            print(json.dumps(result))
        else:
            print(f"Wrote {args.skill} receipt to {feature_dir}")
        return 0

    result = verify_skill_receipts(
        feature_dir=feature_dir,
        command_name=args.command,
        required_skills=list(args.required_skill),
        recommended_skills=list(args.recommended_skill),
        allow_not_needed_required=list(args.allow_not_needed_required),
        require_artifacts_for_ran=bool(args.require_artifacts_for_ran),
        require_provenance_for_ran=bool(args.require_provenance_for_ran),
        strict_recommended=bool(args.strict_recommended),
    )
    if args.json:
        print(json.dumps(result))
    else:
        if result["status"] == "PASS":
            print(f"PASS {result['command']} skill receipts")
        else:
            print(f"FAIL {result['command']} skill receipts")
        for finding in result["findings"]:
            print(f"- {finding['severity']}: {finding['skill'] or 'receipt'}: {finding['message']}")
    return 0 if result["status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
