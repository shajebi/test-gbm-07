<#
.SYNOPSIS
  Wrapper for general gobuildme commands with installed CLI resolution fallback.

.DESCRIPTION
  Resolution order:
    1) <git-root>\.venv\Scripts\gobuildme.exe
    2) gobuildme in PATH
    3) uv run gobuildme
    4) local source checkout via python -m gobuildme_cli
#>

[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Args
)

$ErrorActionPreference = "Stop"

function Write-Usage {
    Write-Host "GoBuildMe CLI Wrapper"
    Write-Host ""
    Write-Host "Usage:"
    Write-Host "  gbm-cli.ps1 <gobuildme-args...>"
    Write-Host ""
    Write-Host "Examples:"
    Write-Host "  gbm-cli.ps1 verify run --feature-dir `"$FEATURE_DIR`" --json"
    Write-Host "  gbm-cli.ps1 review run --feature-dir `"$FEATURE_DIR`" --json"
    Write-Host "  gbm-cli.ps1 push run --feature-dir `"$FEATURE_DIR`" --json"
}

function Resolve-Runner {
    $gitRoot = (& git rev-parse --show-toplevel 2>$null)
    if (-not $gitRoot) { $gitRoot = (Get-Location).Path }

    $venvCli = Join-Path $gitRoot ".venv\Scripts\gobuildme.exe"
    if (Test-Path $venvCli -PathType Leaf) {
        return @($venvCli)
    }
    if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
        return @("gobuildme")
    }
    if (Get-Command uv -ErrorAction SilentlyContinue) {
        return @("uv", "run", "gobuildme")
    }
    $repoSrc = Join-Path $gitRoot "src"
    if ((Test-Path $repoSrc -PathType Container) -and (Get-Command python -ErrorAction SilentlyContinue)) {
        return @("python", "-m", "gobuildme_cli")
    }
    if ((Test-Path $repoSrc -PathType Container) -and (Get-Command python3 -ErrorAction SilentlyContinue)) {
        return @("python3", "-m", "gobuildme_cli")
    }

    throw "Could not locate gobuildme CLI (venv, PATH, uv run, or python module)."
}

function Invoke-Runner {
    param(
        [string[]]$RunnerParts,
        [string[]]$CommandArgs
    )
    $exe = $RunnerParts[0]
    $prefix = @()
    if ($RunnerParts.Count -gt 1) {
        $prefix = $RunnerParts[1..($RunnerParts.Count - 1)]
    }
    $previousPythonPath = $env:PYTHONPATH
    try {
        if ($prefix.Count -ge 2 -and $prefix[0] -eq "-m" -and $prefix[1] -eq "gobuildme_cli") {
            $gitRoot = (& git rev-parse --show-toplevel 2>$null)
            if (-not $gitRoot) { $gitRoot = (Get-Location).Path }
            $repoSrc = Join-Path $gitRoot "src"
            if (Test-Path $repoSrc -PathType Container) {
                if ($previousPythonPath) {
                    $env:PYTHONPATH = "$repoSrc$([IO.Path]::PathSeparator)$previousPythonPath"
                } else {
                    $env:PYTHONPATH = $repoSrc
                }
            }
        }
        & $exe @prefix @CommandArgs
        return $LASTEXITCODE
    } finally {
        if ($null -eq $previousPythonPath) {
            Remove-Item Env:PYTHONPATH -ErrorAction SilentlyContinue
        } else {
            $env:PYTHONPATH = $previousPythonPath
        }
    }
}

if (-not $Args -or $Args.Count -eq 0) {
    Write-Usage
    exit 1
}

if ($Args[0] -in @("help", "-h", "--help")) {
    Write-Usage
    exit 0
}

$runner = Resolve-Runner
$exitCode = Invoke-Runner -RunnerParts $runner -CommandArgs $Args
exit $exitCode
