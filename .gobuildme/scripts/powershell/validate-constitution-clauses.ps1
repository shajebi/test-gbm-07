<#
.SYNOPSIS
    Emit a machine-readable constitution clause review for /gbm.verify.
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pyScript = Join-Path $scriptDir ".." "validate-constitution-clauses.py"

function Test-CompatiblePython {
    param([string]$Candidate)
    if (-not $Candidate) { return $false }
    $null = Get-Command $Candidate -ErrorAction SilentlyContinue
    if (-not $?) { return $false }
    & $Candidate -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' *> $null
    return ($LASTEXITCODE -eq 0)
}

$candidates = @()
if ($env:PYTHON_CMD) { $candidates += $env:PYTHON_CMD }
$candidates += @("python3.11", "python3", "python")

foreach ($candidate in $candidates) {
    if (Test-CompatiblePython $candidate) {
        & $candidate $pyScript @args
        exit $LASTEXITCODE
    }
}

Write-Error "validate-constitution-clauses requires Python 3.11+."
exit 1
