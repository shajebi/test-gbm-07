#!/usr/bin/env python3
"""Emit a deterministic per-feature locked-decisions validation result for /gbm.verify."""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from gobuildme_cli.core.dev_environment_sync import DecisionRecord

_SCRIPT_DIR = Path(__file__).resolve().parent
if str(_SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPT_DIR))
from _gbm_script_bootstrap import bootstrap_runtime  # noqa: E402

bootstrap_runtime(__file__)


def _load_parse_decision_records():
    from gobuildme_cli.core.dev_environment_sync import parse_decision_records

    return parse_decision_records


_STOPWORDS = {
    "a",
    "an",
    "and",
    "are",
    "as",
    "be",
    "by",
    "for",
    "from",
    "in",
    "is",
    "it",
    "of",
    "on",
    "or",
    "that",
    "the",
    "to",
    "use",
    "with",
}
_ACK_PHRASES = ("locked decision", "locked decisions", "as decided", "per decision", "decisions are honored", "locked:")
_PROJECT_LEVEL_KEYWORDS = (
    "tooling",
    "toolchain",
    "runtime",
    "framework",
    "package manager",
    "dependency",
    "install",
    "run",
    "test",
    "build",
    "lint",
    "serve",
    "serving",
    "repo layout",
    "workspace",
    "monorepo",
    "service topology",
    "uv",
    "poetry",
    "pip",
    "npm",
    "pnpm",
    "yarn",
    "docker",
    "compose",
)
_VISUAL_REGRESSION_REQUIREMENT_RE = re.compile(
    r"(screenshot[- ]compar|compar(?:e|ison).{0,24}screenshot|baseline screenshot|visual regression|pixel[- ]diff|image snapshot|tohavescreenshot|snapshot baseline)",
    re.IGNORECASE,
)
_VISUAL_REGRESSION_NEGATION_RE = re.compile(
    r"((dom|text|attribute)[ -]?assertions?.{0,40}(instead of|rather than|over).{0,24}(screenshot|visual regression))|"
    r"((no|without).{0,16}(screenshot|visual regression).{0,16}(comparison|baseline))",
    re.IGNORECASE,
)
_VISUAL_REGRESSION_CODE_PATTERNS = (
    re.compile(r"\btoHaveScreenshot\s*\(", re.IGNORECASE),
    re.compile(r"\bto_have_screenshot\s*\(", re.IGNORECASE),
    re.compile(r"\btoMatchImageSnapshot\s*\(", re.IGNORECASE),
    re.compile(r"\bmatchImageSnapshot\s*\(", re.IGNORECASE),
    re.compile(r"\bpercySnapshot\s*\(", re.IGNORECASE),
    re.compile(r"\bpercyScreenshot\s*\(", re.IGNORECASE),
)
_VISUAL_REGRESSION_ARTIFACT_PATTERNS = (
    re.compile(r"__image_snapshots__", re.IGNORECASE),
    re.compile(r"__screenshots__", re.IGNORECASE),
    re.compile(r"__snapshots__", re.IGNORECASE),
    re.compile(r"to_have_screenshot", re.IGNORECASE),
)
_VISUAL_PROOF_FILE_PATTERNS = (
    re.compile(r"visual[-_ ]regression[-_ ](?:proof|evidence)\.json$", re.IGNORECASE),
    re.compile(r"visual[-_ ]proof\.json$", re.IGNORECASE),
)
_VISUAL_VERIFICATION_TOPIC_RE = re.compile(
    r"(visual|screenshot|snapshot|playwright|browser|frontend|ui verification|ui test)",
    re.IGNORECASE,
)
_COMMENT_PREFIXES = ("#", "//", "/*", "*", "<!--")
_TEXT_SUFFIXES = {".py", ".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs", ".md", ".txt", ".json", ".yaml", ".yml"}
_SKIP_DIR_NAMES = {".git", ".venv", "node_modules", "dist", "build", ".next", "__pycache__"}


def _read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except OSError:
        return ""


def _feature_slug_from_dir(feature_dir: Path) -> str:
    parts = feature_dir.resolve().parts
    if "specs" in parts:
        specs_index = parts.index("specs")
        if len(parts) > specs_index + 3 and parts[specs_index + 1] == "epics":
            return f"{parts[specs_index + 2]}--{parts[specs_index + 3]}"
    return feature_dir.name


def _repo_root_from_feature_dir(feature_dir: Path) -> Path | None:
    resolved = feature_dir.resolve()
    for candidate in (resolved, *resolved.parents):
        if candidate.name == ".gobuildme":
            return candidate.parent
    return None


def _locked_records(feature_dir: Path) -> list[DecisionRecord]:
    decisions_path = feature_dir / "decisions.md"
    if not decisions_path.is_file():
        return []
    parse_decision_records = _load_parse_decision_records()
    return [record for record in parse_decision_records(_read_text(decisions_path)) if record.status == "locked"]


def _project_level(record: DecisionRecord) -> bool:
    lowered = record.text
    return any(keyword in lowered for keyword in _PROJECT_LEVEL_KEYWORDS)


def _keywords(record: DecisionRecord) -> list[str]:
    words = re.findall(r"[a-z0-9][a-z0-9._/-]+", record.text.lower())
    unique: list[str] = []
    for word in words:
        if len(word) < 3 or word in _STOPWORDS:
            continue
        if word not in unique:
            unique.append(word)
    return unique[:8]


def _artifact_matches(text: str, record: DecisionRecord) -> bool:
    lowered = text.lower()
    exact_candidates = [
        record.summary.lower(),
        record.fields.get("decision", "").strip().lower(),
        record.fields.get("constraint", "").strip().lower(),
        record.title.strip().lower(),
    ]
    for candidate in exact_candidates:
        if candidate and len(candidate) >= 6 and candidate in lowered:
            return True

    keywords = _keywords(record)
    matched = [keyword for keyword in keywords if keyword in lowered]
    if len(matched) >= 2:
        return True
    if matched and any(phrase in lowered for phrase in _ACK_PHRASES):
        return True
    return False


def _requires_visual_regression(record: DecisionRecord) -> bool:
    text = record.text
    if not _VISUAL_REGRESSION_REQUIREMENT_RE.search(text):
        return False
    if _VISUAL_REGRESSION_NEGATION_RE.search(text):
        return False
    return True


def _decision_touches_visual_verification(record: DecisionRecord) -> bool:
    return bool(_VISUAL_VERIFICATION_TOPIC_RE.search(record.text))


def _iter_visual_evidence_files(repo_root: Path, feature_dir: Path) -> list[Path]:
    candidates: list[Path] = []
    seen: set[Path] = set()

    def add(path: Path) -> None:
        try:
            resolved = path.resolve()
        except OSError:
            return
        if not resolved.is_file():
            return
        if resolved.suffix.lower() not in _TEXT_SUFFIXES:
            return
        if resolved in seen:
            return
        if any(part in _SKIP_DIR_NAMES for part in resolved.parts):
            return
        seen.add(resolved)
        candidates.append(resolved)

    scope_path = feature_dir / "scope.json"
    if scope_path.is_file():
        try:
            scope_payload = json.loads(scope_path.read_text(encoding="utf-8"))
        except Exception:
            scope_payload = {}
        allowed_files = scope_payload.get("allowed_files") if isinstance(scope_payload, dict) else []
        if isinstance(allowed_files, list):
            for rel in allowed_files:
                rel_text = str(rel).strip()
                if not rel_text:
                    continue
                add(repo_root / rel_text)

    for rel_root in ("tests", "test", "e2e", "frontend", "backend", "src", "app", "apps", "packages", "services"):
        root = repo_root / rel_root
        if not root.is_dir():
            continue
        for path in root.rglob("*"):
            if path.is_file():
                add(path)

    return candidates


def _find_visual_regression_evidence(repo_root: Path | None, feature_dir: Path) -> list[str]:
    evidence, _candidate, _state = _collect_visual_regression_evidence(repo_root, feature_dir)
    return evidence


def _read_visual_regression_proof(path: Path, repo_root: Path) -> tuple[str, str] | None:
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return None
    if not isinstance(payload, dict):
        return None

    baseline = str(payload.get("baseline_artifact") or payload.get("baseline") or "").strip()
    current = str(payload.get("current_artifact") or payload.get("current") or "").strip()
    comparison = str(payload.get("comparison_artifact") or payload.get("comparison") or "").strip()

    approval_state = str(payload.get("approval_state") or payload.get("status") or "").strip().lower()
    if payload.get("approved") is True and not approval_state:
        approval_state = "approved"
    if approval_state in {"pass", "passed"}:
        approval_state = "approved"
    if approval_state in {"candidate", "pending", "pending_manual", "needs_approval"}:
        approval_state = "pending_manual"

    if not (baseline and current and comparison and approval_state):
        return None
    anchor_dir = path.parent
    for artifact_ref in (baseline, current, comparison):
        artifact_path = Path(artifact_ref)
        candidates: list[Path] = []
        if artifact_path.is_absolute():
            candidates.append(artifact_path)
        else:
            candidates.extend([repo_root / artifact_path, anchor_dir / artifact_path])

        resolved_ok = False
        for candidate in candidates:
            try:
                resolved = candidate.resolve()
                resolved.relative_to(repo_root.resolve())
            except (OSError, ValueError):
                continue
            if resolved.is_file():
                resolved_ok = True
                break
        if not resolved_ok:
            return None
    try:
        rel = path.resolve().relative_to(repo_root.resolve()).as_posix()
    except ValueError:
        rel = path.as_posix()
    return rel, approval_state


def _repo_relative(path: Path, repo_root: Path) -> str:
    try:
        return path.resolve().relative_to(repo_root.resolve()).as_posix()
    except ValueError:
        return path.as_posix()


def _visual_artifacts_resolve(repo_root: Path, anchor_dir: Path, refs: list[str]) -> bool:
    if not refs or any(not ref for ref in refs):
        return False
    for artifact_ref in refs:
        artifact_path = Path(artifact_ref)
        candidates: list[Path] = []
        if artifact_path.is_absolute():
            candidates.append(artifact_path)
        else:
            candidates.extend([repo_root / artifact_path, anchor_dir / artifact_path])

        resolved_ok = False
        for candidate in candidates:
            try:
                resolved = candidate.resolve()
                resolved.relative_to(repo_root.resolve())
            except (OSError, ValueError):
                continue
            if resolved.is_file():
                resolved_ok = True
                break
        if not resolved_ok:
            return False
    return True


def _read_end_state_visual_evidence(repo_root: Path, feature_dir: Path) -> tuple[list[str], list[str], str]:
    path = feature_dir / "validation" / "end-state-verification.json"
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return [], [], "missing"
    if not isinstance(payload, dict):
        return [], [], "missing"

    suites = payload.get("suites")
    if not isinstance(suites, list):
        return [], [], "missing"

    accepted: list[str] = []
    candidates: list[str] = []
    state = "missing"
    anchor = f"{_repo_relative(path, repo_root)}#"
    for suite in suites:
        if not isinstance(suite, dict):
            continue
        if str(suite.get("status", "")).strip().lower() != "passed":
            continue
        visual = suite.get("visual_evidence")
        if not isinstance(visual, dict):
            continue
        suite_id = str(suite.get("suite_id") or visual.get("suite_id") or "visual").strip()
        evidence_ref = f"{anchor}{suite_id}"
        approval_state = str(visual.get("approval_state") or visual.get("status") or "").strip().lower()
        if approval_state in {"pass", "passed"}:
            approval_state = "approved"

        if approval_state == "pending_first_run_baseline":
            if str(visual.get("reason") or "").strip():
                accepted.append(evidence_ref)
                if state != "approved":
                    state = "pending_first_run_baseline"
            continue

        if approval_state in {"candidate", "pending", "pending_manual", "needs_approval"}:
            candidates.append(evidence_ref)
            if state not in {"approved", "pending_first_run_baseline"}:
                state = "pending_manual"
            continue

        if approval_state != "approved":
            continue

        refs = [
            str(visual.get("baseline_artifact") or visual.get("baseline") or "").strip(),
            str(visual.get("current_artifact") or visual.get("current") or "").strip(),
            str(visual.get("comparison_artifact") or visual.get("comparison") or "").strip(),
        ]
        if _visual_artifacts_resolve(repo_root, path.parent, refs):
            accepted.append(evidence_ref)
            state = "approved"

    return accepted, candidates, state


def _iter_visual_proof_files(repo_root: Path, feature_dir: Path) -> list[Path]:
    feature_slug = _feature_slug_from_dir(feature_dir)
    candidates: list[Path] = []
    search_roots = [
        repo_root / ".gobuildme" / "test-results" / feature_slug,
        repo_root / ".gobuildme" / "review" / feature_slug / "raw",
        feature_dir / "validation",
    ]
    seen: set[Path] = set()
    for root in search_roots:
        if not root.is_dir():
            continue
        for path in root.rglob("*.json"):
            if not path.is_file():
                continue
            if not any(pattern.search(path.name) for pattern in _VISUAL_PROOF_FILE_PATTERNS):
                continue
            resolved = path.resolve()
            if resolved in seen:
                continue
            seen.add(resolved)
            candidates.append(resolved)
    return candidates


def _collect_visual_regression_evidence(repo_root: Path | None, feature_dir: Path) -> tuple[list[str], list[str], str]:
    if repo_root is None:
        return [], [], "missing"

    approved_evidence: list[str] = []
    candidate_evidence: list[str] = []
    approval_state = "missing"
    feature_slug = _feature_slug_from_dir(feature_dir)
    runtime_artifact_dirs = [
        repo_root / ".gobuildme" / "test-results" / feature_slug,
        repo_root / ".gobuildme" / "review" / feature_slug / "raw",
    ]
    for artifact_dir in runtime_artifact_dirs:
        if artifact_dir.is_dir():
            for path in artifact_dir.rglob("*"):
                if path.is_file():
                    text = _read_text(path)
                    if text and any(pattern.search(text) for pattern in _VISUAL_REGRESSION_ARTIFACT_PATTERNS):
                        approved_evidence.append(path.relative_to(repo_root).as_posix())

    for proof_file in _iter_visual_proof_files(repo_root, feature_dir):
        proof = _read_visual_regression_proof(proof_file, repo_root)
        if proof is None:
            continue
        rel_path, state = proof
        if state == "approved":
            approved_evidence.append(rel_path)
            approval_state = "approved"
        else:
            candidate_evidence.append(rel_path)
            if approval_state != "approved":
                approval_state = "pending_manual"

    end_state_evidence, end_state_candidates, end_state_state = _read_end_state_visual_evidence(repo_root, feature_dir)
    if end_state_evidence:
        approved_evidence.extend(end_state_evidence)
        if approval_state != "approved":
            approval_state = end_state_state
    if end_state_candidates:
        candidate_evidence.extend(end_state_candidates)
        if approval_state not in {"approved", "pending_first_run_baseline"}:
            approval_state = "pending_manual"

    for path in _iter_visual_evidence_files(repo_root, feature_dir):
        text = _read_text(path)
        if not text:
            continue
        if _has_visual_regression_code_evidence(text):
            approved_evidence.append(path.relative_to(repo_root).as_posix())
            approval_state = "approved"
        if len(approved_evidence) >= 8:
            break

    # De-duplicate while preserving order.
    approved_unique = list(dict.fromkeys(approved_evidence))
    candidate_unique = [item for item in dict.fromkeys(candidate_evidence) if item not in approved_unique]
    return approved_unique, candidate_unique, approval_state


def _has_visual_regression_code_evidence(text: str) -> bool:
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line or line.startswith(_COMMENT_PREFIXES):
            continue
        if any(pattern.search(line) for pattern in _VISUAL_REGRESSION_CODE_PATTERNS):
            return True
    return False


def _load_artifact_texts(feature_dir: Path) -> dict[str, str]:
    repo_root = _repo_root_from_feature_dir(feature_dir)
    feature_slug = _feature_slug_from_dir(feature_dir)
    implementation_summary = (
        repo_root / ".docs" / "implementations" / feature_slug / "implementation-summary.md"
        if repo_root is not None
        else Path("__missing__")
    )
    dev_environment = repo_root / ".gobuildme" / "policies" / "dev-environment.md" if repo_root is not None else Path("__missing__")
    return {
        "request.md": _read_text(feature_dir / "request.md"),
        "spec.md": _read_text(feature_dir / "spec.md"),
        "plan.md": _read_text(feature_dir / "plan.md"),
        "tasks.md": _read_text(feature_dir / "tasks.md"),
        "implementation-summary.md": _read_text(implementation_summary),
        "dev-environment.md": _read_text(dev_environment),
    }


def _feature_declares_visual_regression(feature_dir: Path) -> tuple[bool, list[str]]:
    artifact_texts = _load_artifact_texts(feature_dir)
    matched_in: list[str] = []
    for artifact_name in ("request.md", "spec.md"):
        text = artifact_texts.get(artifact_name, "")
        if not text:
            continue
        if _VISUAL_REGRESSION_REQUIREMENT_RE.search(text) and not _VISUAL_REGRESSION_NEGATION_RE.search(text):
            matched_in.append(artifact_name)
    return bool(matched_in), matched_in


def build_result(feature_dir: Path) -> dict[str, object]:
    records = _locked_records(feature_dir)
    if not records:
        return {
            "feature": _feature_slug_from_dir(feature_dir),
            "status": "not_applicable",
            "decision_count": 0,
            "locked_decisions": [],
            "checks": [],
            "violations": [],
        }

    artifact_texts = _load_artifact_texts(feature_dir)
    repo_root = _repo_root_from_feature_dir(feature_dir)
    visual_regression_evidence, visual_regression_candidates, visual_regression_approval_state = _collect_visual_regression_evidence(
        repo_root, feature_dir
    )
    feature_visual_regression_required, feature_visual_sources = _feature_declares_visual_regression(feature_dir)
    checks: list[dict[str, object]] = []
    violations: list[str] = []

    for record in records:
        matched_in: list[str] = []
        if _artifact_matches(artifact_texts["plan.md"], record):
            matched_in.append("plan.md")
        if _artifact_matches(artifact_texts["tasks.md"], record):
            matched_in.append("tasks.md")
        if _artifact_matches(artifact_texts["implementation-summary.md"], record):
            matched_in.append("implementation-summary.md")

        missing_in: list[str] = []
        if "implementation-summary.md" not in matched_in:
            missing_in.append("implementation-summary.md")

        project_level = _project_level(record)
        if project_level:
            if _artifact_matches(artifact_texts["dev-environment.md"], record):
                matched_in.append("dev-environment.md")
            else:
                missing_in.append("dev-environment.md")

        visual_regression_required = _requires_visual_regression(record)
        if visual_regression_required and not visual_regression_evidence:
            if visual_regression_candidates:
                missing_in.append("visual-regression-approval")
            else:
                missing_in.append("visual-regression-evidence")

        status = "honored" if not missing_in else "violated"
        if status == "violated":
            violations.append(f"{record.summary} missing from {', '.join(missing_in)}")

        checks.append(
            {
                "title": record.title,
                "summary": record.summary,
                "project_level": project_level,
                "visual_regression_required": visual_regression_required,
                "visual_regression_evidence": visual_regression_evidence if visual_regression_required else [],
                "visual_regression_candidates": visual_regression_candidates if visual_regression_required else [],
                "visual_regression_approval_state": visual_regression_approval_state if visual_regression_required else "missing",
                "status": status,
                "matched_in": matched_in,
                "missing_in": missing_in,
            }
        )

    if feature_visual_regression_required:
        feature_missing: list[str] = []
        if not visual_regression_evidence:
            if visual_regression_candidates:
                feature_missing.append("visual-regression-approval")
            else:
                feature_missing.append("visual-regression-evidence")
        if not any(_decision_touches_visual_verification(record) for record in records):
            feature_missing.append("locked-visual-verification-decision")

        feature_status = "honored" if not feature_missing else "violated"
        if feature_status == "violated":
            violations.append(
                "Feature artifacts require screenshot-comparison visual regression coverage but the locked decision/evidence chain does not preserve it"
            )
        checks.append(
            {
                "title": "Feature-level visual regression requirement",
                "summary": "Feature artifacts require screenshot-comparison visual regression coverage",
                "project_level": False,
                "visual_regression_required": True,
                "visual_regression_evidence": visual_regression_evidence,
                "visual_regression_candidates": visual_regression_candidates,
                "visual_regression_approval_state": visual_regression_approval_state,
                "status": feature_status,
                "matched_in": feature_visual_sources,
                "missing_in": feature_missing,
            }
        )

    return {
        "feature": _feature_slug_from_dir(feature_dir),
        "status": "passed" if not violations else "failed",
        "decision_count": len(records),
        "locked_decisions": [record.summary for record in records],
        "checks": checks,
        "violations": violations,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--feature-dir", required=True, help="Feature directory containing decisions.md")
    parser.add_argument("--json", action="store_true", help="Emit JSON result")
    args = parser.parse_args(argv)

    feature_dir = Path(args.feature_dir).resolve()
    if not feature_dir.is_dir():
        print("ERROR: Cannot resolve feature directory", file=sys.stderr)
        return 1

    result = build_result(feature_dir)
    if args.json:
        print(json.dumps(result))
    else:
        print(f"Locked decisions: {result['status']}")
        print(f"Feature: {result['feature']}")
        print(f"Decision count: {result['decision_count']}")
        for violation in result["violations"]:
            print(f"- {violation}")

    return 1 if result["status"] == "failed" else 0


if __name__ == "__main__":
    raise SystemExit(main())
