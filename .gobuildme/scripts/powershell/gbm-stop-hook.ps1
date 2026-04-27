#!/usr/bin/env pwsh
# Purpose : Claude Stop/SubagentStop/TeammateIdle hook adapter for GoBuildMe continuation checks.

$ErrorActionPreference = "Stop"
& "$PSScriptRoot/gbm-harness.ps1" "claude-hook" "--input-file" "-"
exit $LASTEXITCODE
