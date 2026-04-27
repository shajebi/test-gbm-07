#!/usr/bin/env bash
# Purpose : Refresh the GoBuildMe skills manifest (compact registry + detailed indexes).
# Why     : Post-command hooks and manual invocation need a shell-friendly way to keep
#           the skills manifest up to date without invoking the full CLI.
# How     : Sets PYTHONPATH for dev mode, then calls the Python refresh_all() function
#           from gobuildme_cli.harness.skills. Supports --feature flag.

# Usage: refresh-manifest.sh [--feature <name>]

set -euo pipefail

# ============================================================================
# Configuration
# ============================================================================

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ANSI color codes (basic colors for cross-terminal compatibility)
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# ============================================================================
# Help & Usage
# ============================================================================

print_usage() {
    echo "Refresh GoBuildMe Skills Manifest"
    echo ""
    echo "Usage:"
    echo "  refresh-manifest.sh [OPTIONS]"
    echo ""
    echo "OPTIONS:"
    echo "  --feature <name>   Refresh manifest for a specific feature"
    echo "  --help, -h         Show this help message"
    echo ""
    echo "EXAMPLES:"
    echo "  # Refresh manifest"
    echo "  refresh-manifest.sh"
    echo ""
    echo "  # Refresh for a specific feature"
    echo "  refresh-manifest.sh --feature user-auth"
    echo ""
    echo "EXIT CODES:"
    echo "  0  Success"
    echo "  1  Failure (Python not found, module missing, etc.)"
    echo ""
    echo "NOTE: This script is non-blocking by design. Failures produce"
    echo "      warnings but do not crash calling hooks."
}

# ============================================================================
# Argument Parsing (Bash 3.2 compatible - no associative arrays)
# ============================================================================

FEATURE_NAME=""

while [ $# -gt 0 ]; do
    case "$1" in
        --feature)
            if [ $# -lt 2 ]; then
                echo -e "${RED}Error: --feature requires a value${NC}" >&2
                exit 1
            fi
            FEATURE_NAME="$2"
            shift 2
            ;;
        -h|--help|help)
            print_usage
            exit 0
            ;;
        *)
            echo -e "${RED}Error: Unknown option '$1'. Use --help for usage.${NC}" >&2
            exit 1
            ;;
    esac
done

# ============================================================================
# Environment Setup
# ============================================================================

# Source common.sh for get_gobuildme_root and other helpers
source "$SCRIPT_DIR/common.sh"

# ============================================================================
# Prerequisites
# ============================================================================

# Verify GoBuildMe Python runtime is available
if ! resolve_gobuildme_python_cmd >/dev/null 2>&1; then
    echo -e "${YELLOW}Warning: GoBuildMe Python runtime unavailable. Skipping manifest refresh.${NC}" >&2
    exit 0
fi

# Resolve GoBuildMe root (non-fatal if missing - we're non-blocking)
GBM_ROOT=$(get_gobuildme_root 2>/dev/null) || true
if [ -z "$GBM_ROOT" ]; then
    echo -e "${YELLOW}Warning: GoBuildMe root not found. Skipping manifest refresh.${NC}" >&2
    exit 0
fi

# ============================================================================
# Main Logic
# ============================================================================

# Build the Python invocation
# The Python code:
#   1. Imports refresh_all from the skills module
#   2. Imports get_gobuildme_root for root resolution
#   3. Resolves the GoBuildMe root directory
#   4. Calls refresh_all() with appropriate parameters

PYTHON_CODE="
import sys
try:
    from gobuildme_cli.harness.skills import refresh_all
    from gobuildme_cli.core.roots import get_gobuildme_root

    root = get_gobuildme_root()
    if root is None:
        print('Warning: GoBuildMe root not found from Python.', file=sys.stderr)
        sys.exit(0)

    feature = '${FEATURE_NAME}' if '${FEATURE_NAME}' else None

    refresh_all(str(root), feature_name=feature)
except ImportError as e:
    print(f'Warning: Skills module not available: {e}', file=sys.stderr)
    sys.exit(0)
except Exception as e:
    print(f'Warning: Manifest refresh failed: {e}', file=sys.stderr)
    sys.exit(1)
"

# Execute the Python code
# Non-blocking: capture exit code but only warn on failure
if invoke_gobuildme_python -c "$PYTHON_CODE" 2>&1; then
    echo -e "${GREEN}Skills manifest refreshed successfully.${NC}"
else
    exit_code=$?
    echo -e "${YELLOW}Warning: Skills manifest refresh encountered an issue (exit code: $exit_code).${NC}" >&2
    # Non-blocking: exit 0 so calling hooks are not interrupted
    exit 0
fi
