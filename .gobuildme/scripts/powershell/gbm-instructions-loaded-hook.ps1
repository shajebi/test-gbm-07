#!/usr/bin/env pwsh
# Purpose : Claude InstructionsLoaded hook adapter for GoBuildMe hook observability.

$ErrorActionPreference = "Stop"
& "$PSScriptRoot/gbm-harness.ps1" "claude-hook" "--input-file" "-"
exit $LASTEXITCODE
