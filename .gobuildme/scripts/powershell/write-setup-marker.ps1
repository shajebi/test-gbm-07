#!/usr/bin/env pwsh
# Purpose : Write the canonical setup completion marker.
# Why     : Keeps bootstrap and /gbm.setup aligned on one shared setup.done schema.
# How     : Resolves a compatible Python interpreter and invokes the shared helper.
[CmdletBinding()]
param(
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$ArgsFromCaller
)
$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pyScript = Join-Path $scriptDir ".." "write-setup-marker.py"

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

Write-Error "write-setup-marker requires Python 3.11+."
exit 1
