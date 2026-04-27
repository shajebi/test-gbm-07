#!/usr/bin/env pwsh
# Purpose : Verify required and recommended skill receipts for a command.
# Why     : Prevents commands from silently skipping required discovery/quality skills.
# How     : Invokes the shared Python receipt helper in verify mode.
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
        & $candidate $pyScript verify @ArgsFromCaller
        exit $LASTEXITCODE
    }
}

Write-Error "verify-skill-receipts requires Python 3.11+."
exit 1
