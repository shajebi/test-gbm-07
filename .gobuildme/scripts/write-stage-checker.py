#!/usr/bin/env python3
"""Write GoBuildMe stage checker artifacts from canonical inputs."""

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


def _load_writers():
    from gobuildme_cli.core.checker_writers import (
        write_implement_checker,
        write_plan_checker,
        write_push_checker,
        write_review_checker,
        write_verify_checker,
    )

    return write_plan_checker, write_implement_checker, write_review_checker, write_verify_checker, write_push_checker


def _bool_flag(value: str | None) -> bool | None:
    if value is None:
        return None
    lowered = str(value).strip().lower()
    if lowered in {"1", "true", "yes", "on"}:
        return True
    if lowered in {"0", "false", "no", "off"}:
        return False
    raise argparse.ArgumentTypeError(f"Invalid boolean value: {value}")


def _to_int(value: object, default: int = 0) -> int:
    try:
        return int(value)
    except (TypeError, ValueError):
        return default


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Write GoBuildMe stage checker artifacts")
    subparsers = parser.add_subparsers(dest="stage", required=True)

    plan = subparsers.add_parser("plan", help="Write plan-checker.json from canonical plan artifacts and optional payload")
    plan.add_argument("--feature-dir", required=True)
    plan.add_argument("--command-name", default="/gbm.plan")
    plan.add_argument("--status", default="passed")
    plan.add_argument("--iterations", type=int, default=1)
    plan.add_argument("--payload-file")

    implement = subparsers.add_parser("implement", help="Write implement-checker.json and optional architecture-impact.json")
    implement.add_argument("--feature-dir", required=True)
    implement.add_argument("--command-name", default="/gbm.implement")
    implement.add_argument("--lint", default="not_applicable")
    implement.add_argument("--type-check", default="not_applicable")
    implement.add_argument("--targeted-tests", default="not_applicable")
    implement.add_argument("--scope-alignment", default="not_applicable")
    implement.add_argument("--tdd-enforced", default="not_applicable")
    implement.add_argument("--architecture-impact", default="unknown")
    implement.add_argument("--freshness-precheck")
    implement.add_argument("--documentation-action")
    implement.add_argument("--documentation-path", action="append", default=[])
    implement.add_argument("--surface", action="append", default=[])
    implement.add_argument("--notes", default="")

    verify = subparsers.add_parser("verify", help="Write tests-checker.json from a source JSON payload")
    verify.add_argument("--feature-dir", required=True)
    verify.add_argument("--command-name", default="/gbm.verify")
    verify.add_argument("--payload-file", required=True)

    review = subparsers.add_parser("review", help="Write review-checker.json from verify artifacts and review outputs")
    review.add_argument("--feature-dir", required=True)
    review.add_argument("--command-name", default="/gbm.review")
    review.add_argument("--review-decision", required=True)
    review.add_argument("--phase-outcome")
    review.add_argument("--comprehensive-review-available")
    review.add_argument("--comprehensive-review-ran")
    review.add_argument("--raw-output", action="append", default=[])

    push = subparsers.add_parser("push", help="Write push-checker.json from review artifacts and a source JSON payload")
    push.add_argument("--feature-dir", required=True)
    push.add_argument("--command-name", default="/gbm.push")
    push.add_argument("--payload-file", required=True)
    push.add_argument("--phase-outcome")
    push.add_argument("--post-push-ci-status")
    push.add_argument("--post-push-pr-review-status")
    push.add_argument("--post-push-security-review-status")
    push.add_argument("--post-push-comprehensive-review-status")

    return parser


def main() -> int:
    write_plan_checker, write_implement_checker, write_review_checker, write_verify_checker, write_push_checker = _load_writers()
    parser = _build_parser()
    args = parser.parse_args()
    feature_dir = Path(args.feature_dir).resolve()

    if args.stage == "plan":
        payload_data = {}
        if args.payload_file:
            payload_data = json.loads(Path(args.payload_file).read_text(encoding="utf-8"))
            if not isinstance(payload_data, dict):
                raise SystemExit("--payload-file must contain a JSON object for plan stage")
        raw_remaining_issues = payload_data.get("remaining_issues")
        payload = write_plan_checker(
            feature_dir=feature_dir,
            command_name=args.command_name,
            status=str(payload_data.get("status") or args.status),
            iterations=_to_int(payload_data.get("iterations"), args.iterations),
            remaining_issues=raw_remaining_issues if isinstance(raw_remaining_issues, list) else None,
            next_action=str(payload_data.get("next_action") or "").strip() or None,
        )
    elif args.stage == "implement":
        payload = write_implement_checker(
            feature_dir=feature_dir,
            command_name=args.command_name,
            lint=args.lint,
            type_check=args.type_check,
            targeted_tests=args.targeted_tests,
            scope_alignment=args.scope_alignment,
            tdd_enforced=args.tdd_enforced,
            architecture_impact=args.architecture_impact,
            freshness_precheck=args.freshness_precheck,
            documentation_action=args.documentation_action,
            documentation_paths=args.documentation_path,
            surfaces=args.surface,
            notes=args.notes,
        )
    elif args.stage == "review":
        payload = write_review_checker(
            feature_dir=feature_dir,
            command_name=args.command_name,
            review_decision=args.review_decision,
            phase_outcome=args.phase_outcome,
            comprehensive_review_available=_bool_flag(args.comprehensive_review_available),
            comprehensive_review_ran=_bool_flag(args.comprehensive_review_ran),
            raw_outputs=args.raw_output or None,
        )
    elif args.stage == "verify":
        payload = write_verify_checker(
            feature_dir=feature_dir,
            command_name=args.command_name,
            checker_payload=json.loads(Path(args.payload_file).read_text(encoding="utf-8")),
        )
    else:
        source_payload = json.loads(Path(args.payload_file).read_text(encoding="utf-8"))
        if args.post_push_ci_status:
            source_payload["post_push_ci_status"] = args.post_push_ci_status
        if args.post_push_pr_review_status:
            source_payload["post_push_pr_review_status"] = args.post_push_pr_review_status
        if args.post_push_security_review_status:
            source_payload["post_push_security_review_status"] = args.post_push_security_review_status
        if args.post_push_comprehensive_review_status:
            source_payload["post_push_comprehensive_review_status"] = args.post_push_comprehensive_review_status
        payload = write_push_checker(
            feature_dir=feature_dir,
            command_name=args.command_name,
            checker_payload=source_payload,
            phase_outcome=args.phase_outcome,
        )

    print(json.dumps(payload, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
