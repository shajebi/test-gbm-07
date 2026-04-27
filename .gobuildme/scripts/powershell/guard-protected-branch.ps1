<#
.SYNOPSIS
    Prevent commits on protected branches (main, master, develop, etc.)

.DESCRIPTION
    The harness system instructs frequent commits, but these should never
    happen on protected branches. This guard prevents accidental commits
    to main/master when users haven't created a feature branch.

.PARAMETER Quiet
    Suppress informational output (only show errors)

.EXAMPLE
    ./guard-protected-branch.ps1
    ./guard-protected-branch.ps1 -Quiet
#>

param(
    [switch]$Quiet
)

$ErrorActionPreference = "Stop"

# Protected branch patterns
$ProtectedBranches = @("main", "master", "develop", "dev", "staging", "production", "prod")

function Get-CurrentBranch {
    try {
        $branch = git rev-parse --abbrev-ref HEAD 2>$null
        if ($LASTEXITCODE -eq 0) {
            return $branch.Trim()
        }
        return ""
    } catch {
        return ""
    }
}

function Test-IsGitRepository {
    try {
        git rev-parse --git-dir 2>$null | Out-Null
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

# Check if we're in a git repository
if (-not (Test-IsGitRepository)) {
    if (-not $Quiet) {
        Write-Host "[guard] Not a git repository - skipping branch guard" -ForegroundColor Yellow
    }
    exit 0
}

$currentBranch = Get-CurrentBranch

if ([string]::IsNullOrEmpty($currentBranch)) {
    Write-Error "ERROR: Could not determine current branch"
    exit 1
}

# Check if current branch is protected
if ($ProtectedBranches -contains $currentBranch) {
    Write-Host ""
    Write-Host "╔══════════════════════════════════════════════════════════════════╗" -ForegroundColor Red
    Write-Host "║  ❌ COMMIT BLOCKED: You are on protected branch '$currentBranch'" -ForegroundColor Red
    Write-Host "╠══════════════════════════════════════════════════════════════════╣" -ForegroundColor Red
    Write-Host "║  GoBuildMe prevents commits directly to protected branches.      ║" -ForegroundColor Red
    Write-Host "║                                                                  ║" -ForegroundColor Red
    Write-Host "║  To fix this, create a feature branch:                           ║" -ForegroundColor Red
    Write-Host "║     git checkout -b <feature-name>                               ║" -ForegroundColor Red
    Write-Host "║                                                                  ║" -ForegroundColor Red
    Write-Host "║  Then re-run your command.                                       ║" -ForegroundColor Red
    Write-Host "╚══════════════════════════════════════════════════════════════════╝" -ForegroundColor Red
    Write-Host ""
    exit 1
}

# Branch is safe for commits
if (-not $Quiet) {
    Write-Host "[guard] ✓ On feature branch '$currentBranch' - commits allowed" -ForegroundColor Green
}
exit 0

