#!/usr/bin/env pwsh
# Purpose : Prepare workspace/feature context for /gbm.validate.
# Why     : Keeps /gbm.validate runtime decoupled from /gbm.plan setup script wiring.
# How     : Reuses setup-plan path resolution and emits the same JSON contract for
#           validate consumers.

[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Arguments
)

$ErrorActionPreference = "Stop"
$setupPlan = Join-Path $PSScriptRoot "setup-plan.ps1"
& $setupPlan @Arguments
exit $LASTEXITCODE

