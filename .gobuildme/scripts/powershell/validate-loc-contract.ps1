#!/usr/bin/env pwsh
# Purpose : Emit a machine-readable LoC validation result for /gbm.verify.
# Why     : Verify should consume structured LoC status instead of scraping
#           the review/push report.
# How     : Invokes the shared Python validator and forwards all arguments.
[CmdletBinding()]
param(
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$ArgsFromCaller
)
$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pyScript = Join-Path $scriptDir ".." "validate-loc-contract.py"

function Test-CompatiblePython {
    param([string]$Candidate)
    if (-not $Candidate) { return $false }
    try {
        & $Candidate -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" *> $null
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

foreach ($candidate in @($env:PYTHON_CMD, "python3.11", "python3", "python")) {
    if (Test-CompatiblePython $candidate) {
        & $candidate $pyScript @ArgsFromCaller
        exit $LASTEXITCODE
    }
}

Write-Error "validate-loc-contract requires Python 3.11+."
exit 1
