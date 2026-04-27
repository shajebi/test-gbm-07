#!/usr/bin/env pwsh
# Purpose : Claude PreToolUse hook adapter for GoBuildMe action guards.

$ErrorActionPreference = "Stop"
& "$PSScriptRoot/gbm-harness.ps1" "claude-hook" "--input-file" "-"
exit $LASTEXITCODE
