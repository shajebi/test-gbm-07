#!/usr/bin/env pwsh
# Purpose : Sync dev-environment.md from feature decisions and request/spec context.
# Why     : Keeps project-level execution policy aligned with locked decisions.
# How     : Invokes the shared Python sync helper and forwards all arguments.
[CmdletBinding()]
param(
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$ArgsFromCaller
)
$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pyScript = Join-Path $scriptDir ".." "sync-dev-environment.py"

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

Write-Error "sync-dev-environment requires Python 3.11+."
exit 1
