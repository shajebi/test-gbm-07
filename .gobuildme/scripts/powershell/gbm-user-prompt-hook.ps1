#!/usr/bin/env pwsh
# Purpose : Claude UserPromptSubmit hook adapter for GoBuildMe command-state tracking.

$ErrorActionPreference = "Stop"
& "$PSScriptRoot/gbm-harness.ps1" "claude-hook" "--input-file" "-"
exit $LASTEXITCODE
