<#
.SYNOPSIS
  Wrapper for gobuildme harness commands with installed CLI resolution fallback.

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
    Write-Host "GoBuildMe Harness Wrapper"
    Write-Host ""
    Write-Host "Usage:"
    Write-Host "  gbm-harness.ps1 progress seed <feature> <persona> [participants...]"
    Write-Host "  gbm-harness.ps1 progress update <feature>"
    Write-Host "  gbm-harness.ps1 progress show <feature>"
    Write-Host "  gbm-harness.ps1 progress checkpoint <feature> [--command-name ...]"
    Write-Host "  gbm-harness.ps1 progress restore <feature> [--target ...]"
    Write-Host "  gbm-harness.ps1 progress history <feature> [--limit N]"
    Write-Host "  gbm-harness.ps1 progress prune <feature> [--keep N|--delete]"
    Write-Host "  gbm-harness.ps1 progress sync <feature> [--direction push|fetch]"
    Write-Host "  gbm-harness.ps1 task-scope-generate <feature> <task-id> [--run-id rNN]"
    Write-Host "  gbm-harness.ps1 worktree-create <feature> <task-id> [--run-id rNN] [--base-ref <ref>]"
    Write-Host "  gbm-harness.ps1 worktree-remove <feature> <task-id> --run-id rNN [--delete-branch|--keep-branch] [--force]"
    Write-Host "  gbm-harness.ps1 dispatch-task <feature> <task-id> [--run-id rNN] [--persona <id>] [--participant <id> ...]"
    Write-Host "  gbm-harness.ps1 workspace-progress-status <epic> [--json]"
    Write-Host "  gbm-harness.ps1 integrate-results <feature> [--json]"
    Write-Host "  gbm-harness.ps1 design-quality <feature> [--mode auto|full|lite|quickfix] [--enforcement auto|enforce|advisory] [--json]"
    Write-Host "  gbm-harness.ps1 finalize-delivery <feature> [--check-only|--auto-commit]"
    Write-Host "  gbm-harness.ps1 clean-delivery-history [--check-only|--non-interactive]"
    Write-Host "  gbm-harness.ps1 claude-hook [--input-file -|<path>]"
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

function Convert-ProgressSubcommand {
    param([string]$SubCommand)
    switch ($SubCommand) {
        "seed" { return "progress-seed" }
        "update" { return "progress-update" }
        "show" { return "progress-show" }
        "checkpoint" { return "progress-checkpoint" }
        "restore" { return "progress-restore" }
        "history" { return "progress-history" }
        "prune" { return "progress-prune" }
        "sync" { return "progress-sync" }
        default { throw "Unknown progress subcommand: $SubCommand" }
    }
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

if ($Args[0] -eq "progress") {
    if ($Args.Count -lt 2) {
        throw "progress requires a subcommand."
    }
    $mapped = Convert-ProgressSubcommand -SubCommand $Args[1]
    $rest = @()
    if ($Args.Count -gt 2) {
        $rest = $Args[2..($Args.Count - 1)]
    }
    $cmdArgs = @("harness", $mapped) + $rest
    $exitCode = Invoke-Runner -RunnerParts $runner -CommandArgs $cmdArgs
    exit $exitCode
}

# Direct passthrough for other harness commands.
$cmdArgs = @("harness") + $Args
$exitCode = Invoke-Runner -RunnerParts $runner -CommandArgs $cmdArgs
exit $exitCode
