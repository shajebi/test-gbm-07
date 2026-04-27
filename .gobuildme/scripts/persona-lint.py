#!/usr/bin/env python3
"""Cross-platform persona lint CLI."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from gobuildme_cli.core.persona_lint import evaluate_persona_lint


def main() -> int:
    parser = argparse.ArgumentParser(description="Advisory persona coverage checker")
    parser.add_argument("--repo", default=".", help="Repository root")
    parser.add_argument("--feature", default="", help="Feature slug")
    parser.add_argument("--json", action="store_true", help="Emit JSON output")
    args = parser.parse_args()

    result = evaluate_persona_lint(Path(args.repo), feature=args.feature or None)
    if args.json:
        print(json.dumps(result))
        return 0

    if result.get("reason") == "no-persona":
        print("[persona-lint] No persona configured or file missing; skipping.")
        return 0

    for check in result.get("checks", []):
        label = check.get("requirement", "")
        matched = check.get("matched_alias", "")
        if matched and matched != label:
            label = f"{label} via {matched}"
        print(f"{check.get('command', ''):<9} {check.get('status', 'unknown'):<10} {label} ({check.get('file') or 'N/A'})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
