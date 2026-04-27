#!/usr/bin/env pwsh

# Purpose : Refresh the GoBuildMe skills manifest (compact registry + detailed indexes).
# Why     : Post-command hooks and manual invocation need a shell-friendly way to keep
#           the skills manifest up to date without invoking the full CLI.
# How     : Sets PYTHONPATH for dev mode, then calls the Python refresh_all() function
#           from gobuildme_cli.harness.skills. Supports -Feature parameter.

# Usage: refresh-manifest.ps1 [-Feature <name>]

[CmdletBinding()]
param(
    [Parameter()]
    [string]$Feature,

    [Parameter()]
    [switch]$Help
)

$ErrorActionPreference = "Stop"

# ============================================================================
# Help & Usage
# ============================================================================

function Write-Usage {
    Write-Host "Refresh GoBuildMe Skills Manifest"
    Write-Host ""
    Write-Host "Usage:"
    Write-Host "  refresh-manifest.ps1 [OPTIONS]"
    Write-Host ""
    Write-Host "OPTIONS:"
    Write-Host "  -Feature <name>   Refresh manifest for a specific feature"
    Write-Host "  -Help             Show this help message"
    Write-Host ""
    Write-Host "EXAMPLES:"
    Write-Host "  # Refresh manifest"
    Write-Host "  .\refresh-manifest.ps1"
    Write-Host ""
    Write-Host "  # Refresh for a specific feature"
    Write-Host "  .\refresh-manifest.ps1 -Feature user-auth"
    Write-Host ""
    Write-Host "EXIT CODES:"
    Write-Host "  0  Success"
    Write-Host "  1  Failure (Python not found, module missing, etc.)"
    Write-Host ""
    Write-Host "NOTE: This script is non-blocking by design. Failures produce"
    Write-Host "      warnings but do not crash calling hooks."
}

if ($Help) {
    Write-Usage
    exit 0
}

# ============================================================================
# Environment Setup
# ============================================================================

# Source common.ps1 for Get-GoBuildMeRoot and other helpers
. "$PSScriptRoot/common.ps1"

# ============================================================================
# Prerequisites
# ============================================================================

# Verify GoBuildMe Python runtime is available
if (-not (Resolve-PythonCmd)) {
    Write-Host "Warning: GoBuildMe Python runtime unavailable. Skipping manifest refresh." -ForegroundColor Yellow
    exit 0
}

# Resolve GoBuildMe root (non-fatal if missing - we are non-blocking)
$GbmRoot = $null
try {
    $GbmRoot = Get-GoBuildMeRoot
} catch {
    # Ignore errors - root resolution may fail if not in a project
}

if (-not $GbmRoot) {
    Write-Host "Warning: GoBuildMe root not found. Skipping manifest refresh." -ForegroundColor Yellow
    exit 0
}

# ============================================================================
# Main Logic
# ============================================================================

# Build feature value for Python
$featureValue = if ($Feature) { "'$Feature'" } else { "None" }

# Build the Python invocation
$pythonCode = @"
import sys
try:
    from gobuildme_cli.harness.skills import refresh_all
    from gobuildme_cli.core.roots import get_gobuildme_root

    root = get_gobuildme_root()
    if root is None:
        print('Warning: GoBuildMe root not found from Python.', file=sys.stderr)
        sys.exit(0)

    feature = $featureValue

    refresh_all(str(root), feature_name=feature)
except ImportError as e:
    print(f'Warning: Skills module not available: {e}', file=sys.stderr)
    sys.exit(0)
except Exception as e:
    print(f'Warning: Manifest refresh failed: {e}', file=sys.stderr)
    sys.exit(1)
"@

# Execute the Python code
# Non-blocking: capture exit code but only warn on failure
try {
    $output = Invoke-GoBuildMePython -c $pythonCode 2>&1
    $exitCode = $LASTEXITCODE

    if ($exitCode -eq 0) {
        if ($output) {
            Write-Host $output
        }
        Write-Host "Skills manifest refreshed successfully." -ForegroundColor Green
    } else {
        Write-Host "Warning: Skills manifest refresh encountered an issue (exit code: $exitCode)." -ForegroundColor Yellow
        if ($output) {
            Write-Host $output -ForegroundColor Yellow
        }
        # Non-blocking: exit 0 so calling hooks are not interrupted
        exit 0
    }
} catch {
    Write-Host "Warning: Skills manifest refresh failed: $_" -ForegroundColor Yellow
    # Non-blocking: exit 0 so calling hooks are not interrupted
    exit 0
}
