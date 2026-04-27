#!/usr/bin/env python3
"""Locate an installed GoBuildMe CLI runtime for target-side Python scripts."""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Optional


def _repo_src_for_script(script_path: str) -> Optional[Path]:
    candidate = Path(script_path).resolve().parent.parent / "src"
    return candidate if (candidate / "gobuildme_cli").is_dir() else None


def _console_script_python(command_name: str) -> str:
    command_path = shutil.which(command_name)
    if not command_path:
        return ""
    try:
        first_line = Path(command_path).resolve().read_text(encoding="utf-8", errors="ignore").splitlines()[0]
    except (OSError, IndexError):
        return ""
    if not first_line.startswith("#!"):
        return ""
    parts = first_line[2:].strip().split()
    if not parts:
        return ""
    if Path(parts[0]).name == "env" and len(parts) > 1:
        return parts[1]
    return parts[0]


def _candidate_pythons() -> list[str]:
    candidates = [
        os.environ.get("GBM_PYTHON_CMD", ""),
        os.environ.get("PYTHON_CMD", ""),
        _console_script_python("gobuildme"),
        _console_script_python("gbm"),
        sys.executable,
        "python3.13",
        "python3.12",
        "python3.11",
        "python3",
        "python",
    ]
    resolved: list[str] = []
    seen: set[str] = set()
    for candidate in candidates:
        if not candidate:
            continue
        path = candidate if "/" in candidate else shutil.which(candidate)
        if not path:
            continue
        try:
            normalized = str(Path(path).resolve())
        except OSError:
            normalized = path
        if normalized in seen:
            continue
        seen.add(normalized)
        resolved.append(path)
    return resolved


def _python_env(extra_paths: list[Path]) -> dict[str, str]:
    env = os.environ.copy()
    path_entries = [str(path) for path in extra_paths]
    if env.get("PYTHONPATH"):
        path_entries.append(env["PYTHONPATH"])
    if path_entries:
        env["PYTHONPATH"] = os.pathsep.join(path_entries)
    return env


def _is_compatible_python(path: str) -> bool:
    try:
        completed = subprocess.run(
            [path, "-c", "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    except OSError:
        return False
    return completed.returncode == 0


def _can_import_gobuildme(path: str, extra_paths: list[Path]) -> bool:
    try:
        completed = subprocess.run(
            [path, "-c", "import gobuildme_cli"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            env=_python_env(extra_paths),
            check=False,
        )
    except OSError:
        return False
    return completed.returncode == 0


def _current_can_import(extra_paths: list[Path]) -> bool:
    for path in reversed(extra_paths):
        path_text = str(path)
        if path_text not in sys.path:
            sys.path.insert(0, path_text)
    try:
        import gobuildme_cli  # noqa: F401
    except Exception:
        return False
    return True


def bootstrap_runtime(script_path: str) -> None:
    extra_paths = [path for path in [_repo_src_for_script(script_path)] if path is not None]
    if sys.version_info >= (3, 11) and _current_can_import(extra_paths):
        return

    if os.environ.get("GBM_SCRIPT_BOOTSTRAP_REEXEC_ATTEMPTED") == "1":
        raise SystemExit("GoBuildMe CLI runtime is unavailable to this Python interpreter.")

    for candidate in _candidate_pythons():
        try:
            candidate_path = str(Path(candidate).resolve()) if "/" in candidate else str(Path(shutil.which(candidate) or candidate).resolve())
        except OSError:
            candidate_path = candidate
        if not _is_compatible_python(candidate_path):
            continue
        if not _can_import_gobuildme(candidate_path, extra_paths):
            continue
        env = _python_env(extra_paths)
        env["GBM_SCRIPT_BOOTSTRAP_REEXEC_ATTEMPTED"] = "1"
        os.execve(candidate_path, [candidate_path, *sys.argv], env)

    raise SystemExit(
        "GoBuildMe CLI runtime is unavailable. Install the CLI or set GBM_PYTHON_CMD to a Python >=3.11 that can import gobuildme_cli."
    )
