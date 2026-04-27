#!/usr/bin/env pwsh
# Purpose : Persist a machine-readable receipt for one command-level skill invocation.
# Why     : Makes skill execution auditable instead of relying on prompt prose alone.
# How     : Invokes the shared Python receipt helper in write mode.
[CmdletBinding()]
param(
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$ArgsFromCaller
)
$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pyScript = Join-Path $scriptDir ".." "skill-receipts.py"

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
        & $candidate $pyScript write @ArgsFromCaller
        exit $LASTEXITCODE
    }
}

Write-Error "write-skill-receipt requires Python 3.11+."
exit 1
