<#
.SYNOPSIS
    Check if architecture documentation is stale based on git changes.

.DESCRIPTION
    Compares current HEAD with commit recorded in .architecture-meta.yaml,
    counts changed files in key directories.

    Returns:
    - CURRENT:<changed_files> - Architecture is current (exit 0)
    - STALE:<changed_files> - Architecture needs refresh (exit 1)
    - UNKNOWN:<reason> - Cannot determine freshness (exit 0 by default)

.PARAMETER CI
    Exit 1 for UNKNOWN status (strict mode for CI)

.PARAMETER ArchDir
    Specific architecture directory to check

.PARAMETER Threshold
    Override staleness threshold (default: 20)

.EXAMPLE
    .\check-architecture-freshness.ps1
    .\check-architecture-freshness.ps1 -CI
    .\check-architecture-freshness.ps1 -ArchDir ".gobuildme/docs/technical/architecture"
#>

param(
    [switch]$CI,
    [string]$ArchDir = "",
    [int]$Threshold = 20
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# Source common functions
. "$ScriptDir\common.ps1"

# Override threshold from environment if set
if ($env:ARCH_STALENESS_FILES) {
    $Threshold = [int]$env:ARCH_STALENESS_FILES
}

function Get-StatusSummary {
    param(
        [string]$Status,
        [int]$Changed,
        [string]$Reason,
        [string]$LayoutHint = ""
    )

    switch ($Status) {
        "STALE" {
            if ($LayoutHint) { return "STALE:${Changed}:${LayoutHint}" }
            return "STALE:$Changed"
        }
        "UNKNOWN" {
            if ($Reason) { return "UNKNOWN:$Reason" }
            return "UNKNOWN:unknown"
        }
        default {
            if ($LayoutHint) { return "CURRENT:${Changed}:${LayoutHint}" }
            return "CURRENT:$Changed"
        }
    }
}

function Get-ChangedCount {
    param([string]$Result)
    if ($Result -match "^(CURRENT|STALE):(\d+)") { return [int]$Matches[2] }
    return 0
}

function Get-LayoutHint {
    param([string]$Result)
    if ($Result -match ":nonstandard_layout$") { return "nonstandard_layout" }
    return ""
}

function Check-OneArchDir {
    param(
        [string]$ArchDirPath,
        [int]$ThresholdValue
    )

    $metaFile = Join-Path $ArchDirPath ".architecture-meta.yaml"
    if (-not (Test-Path $metaFile)) { return "UNKNOWN:no_meta_file" }

    $gitRoot = Get-YamlValue -File $metaFile -Key "git_repo_root"
    if (-not $gitRoot) { return "UNKNOWN:empty_git_root" }
    # Worktree-safe validation: ".git" may be a file indirection, not a directory.
    $isInsideWorkTree = git -C $gitRoot rev-parse --is-inside-work-tree 2>$null
    if ($LASTEXITCODE -ne 0 -or $isInsideWorkTree -ne "true") { return "UNKNOWN:invalid_git_root" }
    # Stronger validity check: ensure metadata root matches git toplevel.
    $actualGitRoot = git -C $gitRoot rev-parse --show-toplevel 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $actualGitRoot) { return "UNKNOWN:invalid_git_root" }
    try {
        $normalizedMetaRoot = [System.IO.Path]::GetFullPath($gitRoot).TrimEnd('\')
        $normalizedActualRoot = [System.IO.Path]::GetFullPath($actualGitRoot).TrimEnd('\')
    } catch {
        return "UNKNOWN:meta_root_mismatch"
    }
    if ($normalizedMetaRoot -ne $normalizedActualRoot) { return "UNKNOWN:meta_root_mismatch" }

    $gitCommit = Get-YamlValue -File $metaFile -Key "git_commit"
    if (-not $gitCommit) { return "UNKNOWN:no_commit_recorded" }

    # For task worktrees (gbm/task/<feature>/<task-id>/<run-id>), compare against
    # merge-base with feature branch instead of task-branch HEAD to avoid false
    # stale signals from task-local commits.
    $compareRef = "HEAD"
    $currentBranch = git -C $gitRoot rev-parse --abbrev-ref HEAD 2>$null
    if ($LASTEXITCODE -eq 0 -and $currentBranch -and $currentBranch.StartsWith("gbm/task/")) {
        $taskSuffix = $currentBranch.Substring("gbm/task/".Length)
        $parts = $taskSuffix -split "/"
        $featureBranch = if ($parts.Length -ge 1) { $parts[0] } else { "" }
        $featureRef = ""
        if ($featureBranch) {
            git -C $gitRoot show-ref --verify --quiet "refs/heads/$featureBranch" 2>$null
            if ($LASTEXITCODE -eq 0) {
                $featureRef = $featureBranch
            } else {
                git -C $gitRoot show-ref --verify --quiet "refs/remotes/origin/$featureBranch" 2>$null
                if ($LASTEXITCODE -eq 0) {
                    $featureRef = "origin/$featureBranch"
                }
            }
        }
        if ($featureRef) {
            $mergeBase = git -C $gitRoot merge-base HEAD $featureRef 2>$null
            if ($LASTEXITCODE -eq 0 -and $mergeBase) {
                git -C $gitRoot merge-base --is-ancestor $gitCommit $mergeBase 2>$null
                if ($LASTEXITCODE -eq 0) {
                    $compareRef = $mergeBase
                }
            }
        }
    }

    $scopeRoot = Get-YamlValue -File $metaFile -Key "scope_root"
    if (-not $scopeRoot) {
        if ($ArchDirPath -like "*\.gobuildme\docs\technical\architecture") {
            $scopeRoot = (Resolve-Path (Join-Path $ArchDirPath "..\..\..\..")).Path
        }
    }

    $scopeRel = ""
    if ($scopeRoot) {
        if ($scopeRoot -eq $gitRoot) {
            $scopeRel = ""
        } elseif ($scopeRoot.StartsWith($gitRoot)) {
            $scopeRel = $scopeRoot.Substring($gitRoot.Length).TrimStart("\", "/")
        } else {
            return "UNKNOWN:scope_outside_git"
        }
    }

    Push-Location $gitRoot
    try {
        $commitExists = git cat-file -e $gitCommit 2>$null
        if ($LASTEXITCODE -ne 0) { return "UNKNOWN:commit_not_found" }

        $defaultDirs = @("src/", "lib/", "app/", "services/", "pkg/", "internal/", "cmd/", "handlers/", "api/", "core/")
        $scopedDirs = @()
        if ($scopeRel) {
            foreach ($d in $defaultDirs) { $scopedDirs += "$scopeRel/$d" }
        } else {
            $scopedDirs = $defaultDirs
        }

        $changedFiles = git diff --name-only "$gitCommit..$compareRef" -- $scopedDirs 2>$null
        $changed = if ($changedFiles) { ($changedFiles | Measure-Object -Line).Lines } else { 0 }

        if ($changed -eq 0) {
            $scopePath = if ($scopeRel) { "$scopeRel/" } else { "" }
            if ($scopePath) {
                $allFiles = git diff --name-only "$gitCommit..$compareRef" -- $scopePath 2>$null
            } else {
                $allFiles = git diff --name-only "$gitCommit..$compareRef" 2>$null
            }
            $filtered = @()
            if ($allFiles) {
                $filtered = $allFiles | Where-Object {
                    ($_ -notmatch '(^|/)(docs|.github)/') -and
                    ($_ -notmatch '\.(md|txt|rst|lock|json|ya?ml)$')
                }
            }
            $totalChanged = if ($filtered) { ($filtered | Measure-Object -Line).Lines } else { 0 }

            if ($totalChanged -gt $ThresholdValue) { return "STALE:${totalChanged}:nonstandard_layout" }
            if ($totalChanged -gt 0) { return "CURRENT:${totalChanged}:nonstandard_layout" }
        }

        if ($changed -gt $ThresholdValue) { return "STALE:$changed" }
        return "CURRENT:$changed"
    }
    finally {
        Pop-Location
    }
}

# Resolve architecture directories (multi-dir support)
$archDirs = @()
if ($ArchDir) {
    $archDirs = @($ArchDir)
} else {
    $archDirs = Get-ArchitectureDirs
    if (-not $archDirs -or $archDirs.Count -eq 0) {
        Write-Output "UNKNOWN:no_architecture_dir"
        if ($CI) { exit 1 }
        exit 0
    }
}

$overallStatus = "CURRENT"
$overallChanged = 0
$unknownReason = ""
$overallLayoutHint = ""
$details = @()

foreach ($dir in $archDirs) {
    $result = Check-OneArchDir -ArchDirPath $dir -ThresholdValue $Threshold
    $details += "DIR:$dir:$result"

    $status = $result.Split(":")[0]
    $changed = Get-ChangedCount -Result $result
    $layoutHint = Get-LayoutHint -Result $result

    if ($status -eq "STALE") {
        $overallStatus = "STALE"
        if ($changed -gt $overallChanged) { $overallChanged = $changed }
        # Propagate layout hint if present
        if ($layoutHint) { $overallLayoutHint = $layoutHint }
    } elseif ($status -eq "UNKNOWN") {
        if ($overallStatus -ne "STALE") {
            $overallStatus = "UNKNOWN"
            if (-not $unknownReason) { $unknownReason = $result.Substring(8) }
        }
    } else {
        if ($overallStatus -eq "CURRENT" -and $changed -gt $overallChanged) {
            $overallChanged = $changed
        }
        # Propagate layout hint if present (for CURRENT status)
        if ($layoutHint -and -not $overallLayoutHint) { $overallLayoutHint = $layoutHint }
    }
}

Write-Output (Get-StatusSummary -Status $overallStatus -Changed $overallChanged -Reason $unknownReason -LayoutHint $overallLayoutHint)
foreach ($line in $details) { Write-Output $line }

if ($overallStatus -eq "STALE") { exit 1 }
if ($overallStatus -eq "UNKNOWN" -and $CI) { exit 1 }
exit 0
