#!/usr/bin/env python3
"""Shared markdown section parsing for early-artifact validation."""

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

from gobuildme_cli.core.markdown_sections import count_markdown_list_entries, extract_markdown_section, references_metadata_from_text  # noqa: E402


def extract_section(file_path: Path, heading_regex: str) -> str:
    return extract_markdown_section(file_path.read_text(encoding="utf-8"), heading_regex)


def references_metadata(file_path: Path) -> dict[str, object]:
    return references_metadata_from_text(file_path.read_text(encoding="utf-8"))


def main() -> int:
    parser = argparse.ArgumentParser(description="Shared early-artifact markdown section parser")
    sub = parser.add_subparsers(dest="command", required=True)

    extract_cmd = sub.add_parser("extract", help="Extract a markdown section by heading regex")
    extract_cmd.add_argument("--file", required=True)
    extract_cmd.add_argument("--heading-regex", required=True)

    count_cmd = sub.add_parser("count-list", help="Count markdown list entries within a section")
    count_cmd.add_argument("--file", required=True)
    count_cmd.add_argument("--heading-regex", required=True)

    refs_cmd = sub.add_parser("references-meta", help="Return structured metadata about the ## References section")
    refs_cmd.add_argument("--file", required=True)

    refs_field_cmd = sub.add_parser("references-field", help="Return one field from the structured ## References metadata")
    refs_field_cmd.add_argument("--file", required=True)
    refs_field_cmd.add_argument("--field", required=True, choices=("present", "section_text", "list_count", "explicit_none", "provider_backed"))

    args = parser.parse_args()

    if args.command == "extract":
        print(extract_section(Path(args.file), args.heading_regex))
        return 0
    if args.command == "count-list":
        section_text = extract_section(Path(args.file), args.heading_regex)
        print(count_markdown_list_entries(section_text))
        return 0

    metadata = references_metadata(Path(args.file))
    if args.command == "references-meta":
        print(json.dumps(metadata, indent=2))
        return 0

    value = metadata.get(str(args.field))
    if isinstance(value, bool):
        print("true" if value else "false")
    elif value is None:
        print("")
    else:
        print(value)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
