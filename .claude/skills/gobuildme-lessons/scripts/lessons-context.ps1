<#
.SYNOPSIS
    Wrapper script for lessons context collection as a standalone skill.

.DESCRIPTION
    Provides lessons context JSON for the gobuildme-lessons skill.
    Sources the canonical lessons-context.ps1 from the project's scripts
    directory if available, falling back to a minimal standalone
    implementation when project scripts are not present.

    IMPORTANT: This script is a WRAPPER that references the canonical implementation
    in scripts/.archive/powershell/lessons-context.ps1. The canonical script contains the full
    parsing logic, path resolution, and JSON output. This wrapper exists so the
    skill can be invoked independently while keeping a single source of truth
    for the lessons context collection logic.

.EXAMPLE
    .\lessons-context.ps1
#>

$ErrorActionPreference = "Stop"
$SkillScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SkillRoot = Split-Path -Parent $SkillScriptDir
$RepoRoot = Split-Path -Parent (Split-Path -Parent $SkillRoot)

# --- Strategy 1: Use canonical project script if available ---
# The canonical implementation lives at scripts/.archive/powershell/lessons-context.ps1
# relative to the repository root. It sources common.ps1 for path resolution
# helpers and handles the full parsing of lessons-learned.md.

$CanonicalScript = Join-Path $RepoRoot "scripts/.archive/powershell/lessons-context.ps1"

if (Test-Path $CanonicalScript) {
    & $CanonicalScript
    exit $LASTEXITCODE
}

# --- Strategy 2: Check installed project scripts (.gobuildme/scripts/powershell/) ---
# When running inside a target project that has GoBuildMe installed, the
# scripts are at .gobuildme/scripts/powershell/ relative to the project root.

function Find-GoBuildMeRoot {
    $dir = Get-Location
    while ($dir -and $dir.Path -ne [System.IO.Path]::GetPathRoot($dir.Path)) {
        $gbmDir = Join-Path $dir.Path ".gobuildme"
        if (Test-Path $gbmDir -PathType Container) {
            return $dir.Path
        }
        $dir = Split-Path -Parent $dir.Path
        if (-not $dir) { break }
    }
    return $null
}

$GbmProjectRoot = Find-GoBuildMeRoot

if ($GbmProjectRoot) {
    $InstalledScript = Join-Path $GbmProjectRoot ".gobuildme/scripts/powershell/lessons-context.ps1"
    if (Test-Path $InstalledScript) {
        & $InstalledScript
        exit $LASTEXITCODE
    }
}

# --- Strategy 3: Minimal standalone fallback ---
# When neither the canonical nor installed scripts are available, provide a
# minimal JSON output with empty/default values. This allows the skill to
# degrade gracefully rather than fail entirely.
#
# This fallback intentionally does NOT duplicate the full parsing logic from
# the canonical script. If full functionality is needed, install GoBuildMe
# in the project first.

# Determine basic context
$branch = ""
try {
    $branch = git rev-parse --abbrev-ref HEAD 2>$null
    if (-not $branch) { $branch = "" }
} catch {
    $branch = ""
}

# Derive feature_slug from branch
$featureSlug = ""
$protectedBranches = @("main", "master", "develop", "dev", "staging", "production", "prod")
$isReleaseBranch = $branch -match '^release/'
if ($protectedBranches -contains $branch -or $isReleaseBranch) {
    $featureSlug = ""
} else {
    if ($branch -match '--') {
        $epic = $branch -replace '--.*', ''
        $slice = $branch -replace '.*--', ''
        $featureSlug = "$epic/$slice"
    } else {
        $featureSlug = $branch
    }
}

$workspaceRoot = (Get-Location).Path

# Build minimal result
$result = [ordered]@{
    gbm_root                        = $workspaceRoot
    workspace_root                  = $workspaceRoot
    branch                          = $branch
    feature_slug                    = $featureSlug
    lessons_file                    = ""
    lessons_target_path             = ""
    template_path                   = ""
    grounding_context_path          = ""
    grounding_context_template_path = ""
    architecture_dirs               = @()
    entries                         = @()
    active_header                   = ""
    counts                          = [ordered]@{
        total             = 0
        promoted          = 0
        pending_promotion = 0
    }
    needs_archival                  = $false
    SKILLS_MANIFEST_PATH            = ""
    _fallback                       = $true
    _fallback_reason                = "Canonical scripts not found. Install GoBuildMe for full functionality."
}

$result | ConvertTo-Json -Compress -Depth 5
