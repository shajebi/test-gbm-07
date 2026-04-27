#!/usr/bin/env pwsh
# Purpose : Run the shared relevant-context helper with a Python 3.11+ interpreter.
# Why     : Target repos may have multiple Python binaries; command templates must stay deterministic.
# How     : Selects a compatible Python and forwards all args to scripts/relevant-context.py.
[CmdletBinding()]
param(
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$ArgsFromCaller
)
$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pyScript = Join-Path $scriptDir ".." "relevant-context.py"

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

Write-Error "relevant-context helper requires Python 3.11+."
exit 1
