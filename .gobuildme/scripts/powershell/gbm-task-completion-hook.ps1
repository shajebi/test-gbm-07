#!/usr/bin/env pwsh
# Purpose : Claude TaskCompleted hook adapter for GoBuildMe deterministic completion checks.

$ErrorActionPreference = "Stop"
& "$PSScriptRoot/gbm-harness.ps1" "claude-hook" "--input-file" "-"
exit $LASTEXITCODE
