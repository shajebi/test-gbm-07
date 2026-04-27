#!/usr/bin/env pwsh
# Purpose : Claude SessionStart hook adapter for GoBuildMe continuation reload.

$ErrorActionPreference = "Stop"
& "$PSScriptRoot/gbm-harness.ps1" "claude-hook" "--input-file" "-"
exit $LASTEXITCODE
