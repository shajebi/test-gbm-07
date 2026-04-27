<#
.SYNOPSIS
    Get the workflow mode and feature paths for a feature.

.DESCRIPTION
    Reads mode.yaml from feature directory, defaults to "full" if missing.
    Outputs JSON with mode and all relevant paths when -Json is specified.

    Returns (plain mode):
    - lite - Lite workflow (3-5 files, ≤500 LoC)
    - full - Full SDD workflow (default)
    - quickfix - Quickfix workflow (1-2 files, ≤50 LoC)

    Returns (JSON mode):
    {"mode":"lite","feature_dir":"/path/to/feature","branch":"branch-name","gbm_root":"/path/to/gbm","skills_dir":".claude/skills"}

.PARAMETER FeatureDir
    Path to feature directory. If not specified, uses current branch's feature dir.

.PARAMETER Json
    Output JSON with mode and all paths instead of plain mode.

.EXAMPLE
    .\get-feature-mode.ps1
    .\get-feature-mode.ps1 -Json
    .\get-feature-mode.ps1 -FeatureDir ".gobuildme/specs/my-feature"
#>

param(
    [string]$FeatureDir = "",
    [switch]$Json
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# Source common functions
. "$ScriptDir\common.ps1"

# Get GBM root and workspace root
$gbmRoot = Get-GoBuildMeRoot
$workspaceRoot = Get-WorkspaceRoot

# Get current branch
$branch = Get-CurrentBranch

# Resolve feature directory if not specified
if (-not $FeatureDir) {
    $FeatureDir = Get-FeatureDir -FeatureName $branch
}

# Default mode
$mode = "full"

# Check if feature directory exists
if (Test-Path $FeatureDir -PathType Container) {
    # Read mode from mode.yaml if it exists
    $modeFile = Join-Path $FeatureDir "mode.yaml"
    if (Test-Path $modeFile) {
        $detectedMode = Get-YamlValue -File $modeFile -Key "mode"
        # Validate mode value
        switch ($detectedMode) {
            "lite" { $mode = "lite" }
            "full" { $mode = "full" }
            "quickfix" { $mode = "quickfix" }
        }
    }
}

# Get architecture directories
try {
    $archDirs = Get-ArchitectureDirs
    $archDirsStr = if ($archDirs) { $archDirs -join [System.IO.Path]::PathSeparator } else { "" }
} catch {
    $archDirsStr = ""
}

# Get agent-specific skills directory
$skillsDir = Get-SkillsDir

# Output based on mode
if ($Json) {
    [PSCustomObject]@{
        mode = $mode
        feature_dir = $FeatureDir
        branch = $branch
        gbm_root = $gbmRoot
        workspace_root = $workspaceRoot
        architecture_dirs = $archDirsStr
        skills_dir = $skillsDir
    } | ConvertTo-Json -Compress
} else {
    Write-Output $mode
}
