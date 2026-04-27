#!/usr/bin/env python3
"""Emit a safe telemetry parameters JSON payload."""

from __future__ import annotations

import argparse

from gobuildme_cli.core.telemetry_parameters import build_telemetry_parameters


def main() -> int:
    parser = argparse.ArgumentParser(description="Build a telemetry --parameters JSON payload.")
    parser.add_argument("arguments", nargs="?", default="", help="Raw command arguments string")
    args = parser.parse_args()
    print(build_telemetry_parameters(args.arguments))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
