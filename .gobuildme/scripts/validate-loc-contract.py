#!/usr/bin/env python3
"""Emit a machine-readable LoC verification result for /gbm.verify."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from fnmatch import fnmatch
from pathlib import Path
from typing import Any

_SCRIPT_DIR = Path(__file__).resolve().parent
if str(_SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPT_DIR))
from _gbm_script_bootstrap import bootstrap_runtime  # noqa: E402

bootstrap_runtime(__file__)

import yaml  # noqa: E402


def _load_get_constitution_path():
    from gobuildme_cli.core.roots import get_constitution_path

    return get_constitution_path

_DEPENDENCY_MANIFESTS = (
    "package.json",
    "pyproject.toml",
    "requirements.txt",
    "go.mod",
    "Cargo.toml",
    "pom.xml",
    "build.gradle",
    "build.gradle.kts",
)


def _read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except OSError:
        return ""


def _repo_root_from_feature_dir(feature_dir: Path) -> Path | None:
    resolved = feature_dir.resolve()
    for candidate in (resolved, *resolved.parents):
        if candidate.name == ".gobuildme":
            return candidate.parent
    return None


def _extract_loc_constraints(constitution_path: Path) -> dict[str, Any]:
    text = _read_text(constitution_path)
    fence_start = text.find("```yaml")
    while fence_start != -1:
        fence_end = text.find("```", fence_start + 7)
        if fence_end == -1:
            break
        block = text[fence_start + 7 : fence_end].strip()
        if "loc_constraints:" in block:
            try:
                payload = yaml.safe_load(block) or {}
            except yaml.YAMLError:
                return {}
            if isinstance(payload, dict):
                value = payload.get("loc_constraints")
                if isinstance(value, dict):
                    return value
        fence_start = text.find("```yaml", fence_end + 3)
    return {}


def _git_stdout(repo_root: Path, *args: str) -> tuple[int, str]:
    try:
        result = subprocess.run(
            ["git", "-C", str(repo_root), *args],
            check=False,
            capture_output=True,
            text=True,
            timeout=20,
        )
    except (OSError, subprocess.TimeoutExpired):
        return 1, ""
    return result.returncode, result.stdout.strip()


def _resolve_base_ref(repo_root: Path, requested: str) -> tuple[str, str]:
    candidates = [requested, "origin/main", "origin/master"]
    seen: set[str] = set()
    for candidate in candidates:
        if not candidate or candidate in seen:
            continue
        seen.add(candidate)
        rc, out = _git_stdout(repo_root, "rev-parse", candidate)
        if rc == 0 and out:
            return candidate, ""
    return "", f"Unable to resolve base ref ({requested or 'origin/main'})"


def _changed_files(repo_root: Path, base_ref: str) -> list[str]:
    if not base_ref:
        return []
    rc, output = _git_stdout(repo_root, "diff", "--name-only", f"{base_ref}...HEAD")
    if rc != 0:
        return []
    return [line.strip() for line in output.splitlines() if line.strip()]


def _is_excluded(path: str, patterns: list[str]) -> bool:
    normalized = path.replace("\\", "/")
    for pattern in patterns:
        candidate = pattern.strip()
        if candidate and fnmatch(normalized, candidate):
            return True
    return False


def _count_effective_lines(path: Path) -> int:
    count = 0
    in_block = False
    in_py_doc = False
    for raw_line in _read_text(path).splitlines():
        line = raw_line.strip()
        if not line:
            continue

        if line.startswith('"""') or line.startswith("'''"):
            if line.count('"""') >= 2 or line.count("'''") >= 2:
                continue
            in_py_doc = not in_py_doc
            continue
        if in_py_doc:
            continue

        if "/*" in line:
            in_block = True
        if in_block:
            if "*/" in line:
                in_block = False
            continue

        if line.startswith(("//", "#", "--", "<!--")):
            continue
        count += 1
    return count


def _artifact_match(path: str, artifacts: list[dict[str, Any]]) -> tuple[str | None, int | None]:
    normalized = path.replace("\\", "/")
    for artifact in artifacts:
        name = str(artifact.get("name", "")).strip()
        max_loc = int(artifact.get("max_loc") or 0)
        for pattern in artifact.get("paths", []) or []:
            if isinstance(pattern, str) and fnmatch(normalized, pattern):
                return name, max_loc
    return None, None


def build_result(feature_dir: Path) -> dict[str, Any]:
    repo_root = _repo_root_from_feature_dir(feature_dir)
    if repo_root is None:
        return {
            "feature": feature_dir.name,
            "status": "failed",
            "reason": "Could not resolve repo root from feature_dir",
        }

    get_constitution_path = _load_get_constitution_path()
    constitution_path = get_constitution_path(repo_root)
    if constitution_path is None or not constitution_path.is_file():
        return {
            "feature": feature_dir.name,
            "status": "not_applicable",
            "reason": "Constitution path unavailable",
            "enabled": False,
        }

    loc_constraints = _extract_loc_constraints(constitution_path)
    enabled = bool(loc_constraints.get("enabled"))
    if not enabled:
        return {
            "feature": feature_dir.name,
            "status": "not_applicable",
            "reason": "loc_constraints disabled",
            "enabled": False,
        }

    mode = str(loc_constraints.get("mode") or "warn").strip().lower() or "warn"
    max_loc = int(loc_constraints.get("max_loc_per_feature") or 1000)
    max_files = int(loc_constraints.get("max_files_per_feature") or 30)
    analysis = loc_constraints.get("analysis") if isinstance(loc_constraints.get("analysis"), dict) else {}
    base_ref_requested = str(analysis.get("base_ref") or "origin/main").strip()
    base_ref, base_warning = _resolve_base_ref(repo_root, base_ref_requested)
    if not base_ref:
        return {
            "feature": feature_dir.name,
            "status": "warn",
            "reason": base_warning,
            "enabled": True,
            "mode": mode,
            "base_ref": base_ref_requested,
            "totals": {"loc": 0, "files": 0},
            "limits": {"max_loc_per_feature": max_loc, "max_files_per_feature": max_files},
            "artifacts": [],
            "exceeded": [],
            "warnings": [base_warning],
            "blocking": False,
        }

    exclusions = [str(item).strip() for item in (loc_constraints.get("exclude") or []) if str(item).strip()]
    artifacts = [item for item in (loc_constraints.get("artifacts") or []) if isinstance(item, dict)]
    changed_files = _changed_files(repo_root, base_ref)

    artifact_totals: dict[str, dict[str, int]] = {}
    exceeded: list[dict[str, Any]] = []
    changed_dependency_manifests = [path for path in changed_files if path in _DEPENDENCY_MANIFESTS]
    total_loc = 0
    total_files = 0

    for rel_path in changed_files:
        if _is_excluded(rel_path, exclusions):
            continue
        file_path = repo_root / rel_path
        if not file_path.is_file():
            continue
        loc = _count_effective_lines(file_path)
        total_loc += loc
        total_files += 1

        artifact_name, artifact_max = _artifact_match(rel_path, artifacts)
        if artifact_name is None or artifact_max is None:
            continue
        bucket = artifact_totals.setdefault(artifact_name, {"loc": 0, "max_loc": artifact_max})
        bucket["loc"] += loc

    for name, payload in artifact_totals.items():
        if payload["loc"] > payload["max_loc"]:
            exceeded.append(
                {
                    "artifact": name,
                    "loc": payload["loc"],
                    "max_loc": payload["max_loc"],
                    "over_by": payload["loc"] - payload["max_loc"],
                }
            )

    branch_over = total_loc > max_loc or total_files > max_files
    if branch_over or exceeded:
        status = "warn"
    else:
        status = "passed"

    return {
        "feature": feature_dir.name,
        "status": status,
        "enabled": True,
        "mode": mode,
        "base_ref": base_ref,
        "totals": {"loc": total_loc, "files": total_files},
        "limits": {"max_loc_per_feature": max_loc, "max_files_per_feature": max_files},
        "artifacts": [
            {"artifact": name, "loc": payload["loc"], "max_loc": payload["max_loc"]} for name, payload in sorted(artifact_totals.items())
        ],
        "exceeded": exceeded,
        "warnings": [],
        "blocking": False,
        "changed_files": changed_files,
        "changed_dependency_manifests": changed_dependency_manifests,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--feature-dir", required=True, help="Feature directory under .gobuildme/specs")
    parser.add_argument("--json", action="store_true", help="Emit JSON only")
    args = parser.parse_args(argv)

    feature_dir = Path(args.feature_dir).resolve()
    if not feature_dir.is_dir():
        print("ERROR: feature directory not found", file=sys.stderr)
        return 1

    result = build_result(feature_dir)
    if args.json:
        print(json.dumps(result))
    else:
        print(f"LoC validation: {result.get('status', 'failed')}")
        print(f"Feature: {result.get('feature', '')}")
        print(f"Base ref: {result.get('base_ref', '')}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
