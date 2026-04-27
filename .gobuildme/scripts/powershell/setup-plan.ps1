#!/usr/bin/env pwsh
# Purpose : Prepare the `/plan` workspace from PowerShell.
# Why     : Mirrors the bash helper so planners get the right templates on Windows.
# How     : Loads feature paths, verifies branch naming, seeds plan templates, and outputs locations.

# Setup implementation plan for a feature

[CmdletBinding()]
param(
    [switch]$Json,
    [switch]$Help
)

$ErrorActionPreference = 'Stop'

# Show help if requested
if ($Help) {
    Write-Output "Usage: ./setup-plan.ps1 [-Json] [-Help]"
    Write-Output "  -Json     Output results in JSON format"
    Write-Output "  -Help     Show this help message"
    exit 0
}

# Load common functions
. "$PSScriptRoot/common.ps1"

# Surface multi-root ambiguity early (advisory, non-blocking)
Invoke-RootAmbiguityWarning

# Setup completion marker check
$_gbmRootSetup = try { Get-GoBuildMeRoot } catch { $null }
if ($_gbmRootSetup) {
    $_skipSetup = [System.Environment]::GetEnvironmentVariable("GBM_SKIP_SETUP_CHECK")
    if ($null -eq $_skipSetup -or $_skipSetup -ne "true") {
        $_bootstrapStatus = Get-BootstrapStatus -GoBuildMeRoot $_gbmRootSetup
        if ($_bootstrapStatus -ne "complete") {
            $_manifestFile = Join-Path $_gbmRootSetup ".gobuildme/manifest.json"
            $_setupGateMode = Read-SetupGateMode -ManifestPath $_manifestFile
            if ($_setupGateMode -eq "block") {
                Write-Error "❌ Bootstrap Required`n`n   Local project bootstrap is incomplete.`n   Run: gobuildme init --here`n   Or:  /gbm.setup   (compatibility repair)`n   Then retry /gbm.plan`n   To skip: set GBM_SKIP_SETUP_CHECK=true"
                exit 1
            } elseif ($_setupGateMode -ne "off") {
                Write-Warning "⚠️  Bootstrap Recommended: run gobuildme init --here first for best results."
            }
        }
    }
}

# Get all paths and variables from common functions
$paths = Get-FeaturePathsEnv

# Resolve workflow mode (full/lite/quickfix) from feature context.
# $paths.MODE is deployment mode (single/monorepo/workspace).
$workflowModeResolved = "full"
$modeScriptPath = Join-Path $PSScriptRoot "get-feature-mode.ps1"
if ($paths.FEATURE_DIR -and (Test-Path $modeScriptPath -PathType Leaf)) {
    try {
        $detectedMode = (& $modeScriptPath -FeatureDir $paths.FEATURE_DIR 2>$null)
        if ($detectedMode -in @("full", "lite", "quickfix")) {
            $workflowModeResolved = $detectedMode
        }
    } catch {
        # fall back to full
    }
}

# Workspace/monorepo readiness preflight (blocking for /plan).
$workspaceReadiness = Join-Path $PSScriptRoot "check-workspace-readiness.ps1"
if (Test-Path $workspaceReadiness) {
    try {
        & $workspaceReadiness -Mode $workflowModeResolved
        if ($LASTEXITCODE -ne 0) {
            Write-Error "❌ Workspace readiness check failed. Resolve workspace/epic consistency before running /gbm.plan."
            exit 1
        }
    } catch {
        Write-Error "❌ Workspace readiness check failed. Resolve workspace/epic consistency before running /gbm.plan."
        exit 1
    }
}

# Enforce pre-plan spec-quality gate when /gbm.validate has produced a verdict.
$specQualityPath = Join-Path $paths.FEATURE_DIR "validation/spec-quality.json"
if (Test-Path $specQualityPath) {
    $status = ""
    $blockingCount = 0
    try {
        $specQuality = Get-Content $specQualityPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        $status = "$($specQuality.status)".ToLower().Trim()
        if ($specQuality.blocking_items -is [System.Collections.IEnumerable]) {
            $blockingCount = @($specQuality.blocking_items).Count
        }
    } catch {
        $status = ""
        $blockingCount = 0
    }

    if ($status -eq "block") {
        Write-Error "❌ Spec Quality Gate Blocked`n`n   /gbm.validate reported BLOCK for this feature.`n   /gbm.plan is blocked until validation issues are resolved.`n   Blocking items: $blockingCount`n`n   Resolve issues in $specQualityPath`n   Then re-run: /gbm.validate`n   Then retry: /gbm.plan"
        exit 1
    }
}

# Enforce design-quality gate when harness report exists.
$designQualityPath = Join-Path $paths.FEATURE_DIR "validation/design-quality.json"
if (Test-Path $designQualityPath) {
    $designStatus = ""
    try {
        $designQuality = Get-Content $designQualityPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        $designStatus = "$($designQuality.status)".ToLower().Trim()
    } catch {
        $designStatus = ""
    }

    $workflowMode = "$workflowModeResolved".ToLower().Trim()
    if (-not $workflowMode) { $workflowMode = "full" }

    if ($designStatus -eq "design_needs_revision") {
        if ($workflowMode -eq "full") {
            Write-Error "❌ Design Quality Gate Blocked`n`n   harness design-quality reported DESIGN_NEEDS_REVISION.`n   /gbm.plan is blocked in full mode until design issues are resolved.`n`n   Resolve issues in $designQualityPath`n   Then re-run: gobuildme harness design-quality $($paths.CURRENT_BRANCH) --mode full --enforcement enforce --json`n   Then retry: /gbm.plan"
            exit 1
        } elseif ($workflowMode -eq "lite") {
            Write-Error "❌ Design Quality Gate Blocked`n`n   harness design-quality reported DESIGN_NEEDS_REVISION.`n   Strict-lite planning does not allow design-quality failures to pass as warnings.`n`n   Resolve issues in $designQualityPath`n   Then re-run: gobuildme harness design-quality $($paths.CURRENT_BRANCH) --mode lite --enforcement block --json`n   Then retry the lite planning flow."
            exit 1
        }
    }
}

# Check branch context. /gbm.plan allows protected branches for planning work,
# but still warns so downstream implementation stages can require a feature branch.
if (-not (Test-FeatureBranch -Branch $paths.CURRENT_BRANCH -HasGit $paths.HAS_GIT -AllowProtectedBranch)) { 
    exit 1 
}

# /gbm.plan requires an enriched full spec, not the request-phase prospective stub
# and not a lite/quickfix-derived enriched spec.
$specFile = Join-Path $paths.FEATURE_DIR "spec.md"
if (-not (Test-Path $specFile -PathType Leaf)) {
    Write-Error "❌ spec.md not found.`n`n   /gbm.plan requires a full specification.`n   Run: /gbm.specify"
    exit 1
}

Ensure-DefaultTargetingArtifacts -FeatureDir $paths.FEATURE_DIR -ProjectRoot $paths.GBM_ROOT -FeatureSlug $paths.CURRENT_BRANCH -DeploymentMode $paths.MODE

$specFrontmatter = ""
try {
    $specRaw = Get-Content $specFile -Raw -Encoding UTF8
    $match = [regex]::Match($specRaw, '^---\s*\r?\n(.*?)\r?\n---\s*(\r?\n|$)', [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if ($match.Success) {
        $specFrontmatter = $match.Groups[1].Value
    }
} catch {
    $specFrontmatter = ""
}

$specArtifactType = ""
$artifactMatch = [regex]::Match($specFrontmatter, '^\s*artifact_type:\s*["'']?([A-Za-z0-9_.-]+)["'']?\s*$', [System.Text.RegularExpressions.RegexOptions]::Multiline)
if ($artifactMatch.Success) {
    $specArtifactType = $artifactMatch.Groups[1].Value.ToLower().Trim()
}

$specWorkflowMode = ""
$workflowMatch = [regex]::Match($specFrontmatter, '^\s*workflow_mode:\s*["'']?([A-Za-z0-9_.-]+)["'']?\s*$', [System.Text.RegularExpressions.RegexOptions]::Multiline)
if ($workflowMatch.Success) {
    $specWorkflowMode = $workflowMatch.Groups[1].Value.ToLower().Trim()
}

if ($specArtifactType -eq "spec") {
    Write-Error "❌ spec.md is still a minimal prospective artifact (artifact_type: spec).`n`n   Run /gbm.specify to expand it to a full specification before planning."
    exit 1
}

if ($specArtifactType -eq "specify" -and $specWorkflowMode -in @("lite", "quickfix")) {
    Write-Error "❌ spec.md was created in lite/quickfix mode and lacks full specification structure.`n`n   Run /gbm.specify to expand it to a full specification before planning."
    exit 1
}

# Verify that /gbm.specify left machine-readable skill receipts before /gbm.plan
# can proceed in full mode.
$verifySkillScript = Join-Path $PSScriptRoot "verify-skill-receipts.ps1"
if ($workflowModeResolved -eq "full" -and (Test-Path $verifySkillScript -PathType Leaf)) {
    try {
        & $verifySkillScript `
            --feature-dir $paths.FEATURE_DIR `
            --command "gbm.specify" `
            --required-skill "gbm-pattern-discovery" `
            --required-skill "gbm-spec-quality" `
            --allow-not-needed-required "gbm-pattern-discovery" `
            --recommended-skill "gbm-assumption-extractor" `
            --recommended-skill "memex" `
            --recommended-skill "gbm-research-codebase" `
            --recommended-skill "gbm-research" `
            --json *> $null
        if ($LASTEXITCODE -ne 0) { throw "verify-failed" }
    } catch {
        Write-Error "❌ Specify skill receipt verification failed.`n`n   /gbm.plan requires a complete /gbm.specify skill receipt in full mode.`n   Missing or invalid receipts were detected in $($paths.FEATURE_DIR)\validation\specify-skills.json`n`n   Re-run: /gbm.specify`n   Then retry: /gbm.plan"
        exit 1
    }
}

# Copy plan template if it exists, otherwise note it or create empty file
# Use GBM_ROOT (workspace-aware) instead of REPO_ROOT for template location
$template = Join-Path $paths.GBM_ROOT '.gobuildme/templates/plan-template.md'
if (Test-Path $template) { 
    Copy-Item $template $paths.IMPL_PLAN -Force
    Write-Output "Copied plan template to $($paths.IMPL_PLAN)"
} else {
    Write-Warning "Plan template not found at $template"
    # Create a basic plan file if template doesn't exist
    New-Item -ItemType File -Path $paths.IMPL_PLAN -Force | Out-Null
}

# Get agent-specific skills directory
$SkillsDir = ".claude/skills"
try {
    $agentManifest = Join-Path $paths.GBM_ROOT ".gobuildme\manifest.json"
    if (Test-Path $agentManifest) {
        $agentData = Get-Content $agentManifest -Raw | ConvertFrom-Json
        if ($agentData.agent -eq "auggie") { $SkillsDir = ".augment/skills" }
    }
} catch {}

# Resolve workspace repos for context loading (Fix 20 + R4: seed from slice registry for epic branches)
$workspaceRepos = ""
if ($paths.MODE -eq "workspace" -or $paths.MODE -eq "monorepo") {
    $currentRepoRel = ""
    if ($paths.WORKSPACE_ROOT -and $paths.GBM_ROOT -ne $paths.WORKSPACE_ROOT) {
        try {
            $currentRepoRel = [System.IO.Path]::GetRelativePath($paths.WORKSPACE_ROOT, $paths.GBM_ROOT)
        } catch {
            $currentRepoRel = Split-Path $paths.GBM_ROOT -Leaf
        }
    }
    # Seed from slice registry if on an epic branch (contains --)
    $branch = $paths.CURRENT_BRANCH
    if ($branch -and $branch -match '--') {
        $epicName = $branch.Split('--')[0]
        $sliceRegistry = Join-Path $paths.WORKSPACE_ROOT ".gobuildme" "specs" "epics" $epicName "slice-registry.yaml"
        if (Test-Path $sliceRegistry) {
            # Extract repos from slice registry via repo_path: fields (cross-repo slices)
            $registryRepos = @()
            foreach ($line in (Get-Content $sliceRegistry)) {
                if ($line -match 'repo_path:\s*(.+)$') {
                    $val = $Matches[1].Trim().Trim("'", '"')
                    if ($val -and $val -ne 'null') {
                        $registryRepos += $val
                    }
                }
            }
            if ($registryRepos.Count -gt 0) {
                $allRepos = @($currentRepoRel) + $registryRepos | Where-Object { $_ } | Select-Object -Unique
                $workspaceRepos = $allRepos -join ","
            } elseif ($currentRepoRel) {
                $workspaceRepos = $currentRepoRel
            }
        } elseif ($currentRepoRel) {
            $workspaceRepos = $currentRepoRel
        }
    } elseif ($currentRepoRel) {
        $workspaceRepos = $currentRepoRel
    }
}

# Output results
if ($Json) {
    $result = [PSCustomObject]@{
        # Workspace-aware roots
        WORKSPACE_ROOT = $paths.WORKSPACE_ROOT
        GBM_ROOT = $paths.GBM_ROOT
        CONSTITUTION_PATH = $paths.CONSTITUTION_PATH
        ARCHITECTURE_DIRS = $paths.ARCHITECTURE_DIRS
        # Feature paths
        FEATURE_SPEC = $paths.FEATURE_SPEC
        IMPL_PLAN = $paths.IMPL_PLAN
        FEATURE_DIR = $paths.FEATURE_DIR
        BRANCH = $paths.CURRENT_BRANCH
        HAS_GIT = $paths.HAS_GIT
        SKILLS_DIR = $SkillsDir
        workspace_repos = $workspaceRepos
    }
    # Resolve context budget (dependency repos + trimming)
    $ctxBudget = Resolve-ContextBudget -Repos @($workspaceRepos | Where-Object { $_ }) -WorkspaceRoot $paths.WORKSPACE_ROOT
    $result | Add-Member -NotePropertyName context_scope -NotePropertyValue ([ordered]@{
        repos            = $ctxBudget.repos
        dependency_repos = $ctxBudget.dependency_repos
        total_repos      = $ctxBudget.total_repos
    })
    $result | Add-Member -NotePropertyName truncated -NotePropertyValue $ctxBudget.truncated
    $result | Add-Member -NotePropertyName dropped_repos -NotePropertyValue $ctxBudget.dropped_repos
    $result | ConvertTo-Json -Compress
} else {
    Write-Output "WORKSPACE_ROOT: $($paths.WORKSPACE_ROOT)"
    Write-Output "GBM_ROOT: $($paths.GBM_ROOT)"
    Write-Output "FEATURE_SPEC: $($paths.FEATURE_SPEC)"
    Write-Output "IMPL_PLAN: $($paths.IMPL_PLAN)"
    Write-Output "FEATURE_DIR: $($paths.FEATURE_DIR)"
    Write-Output "BRANCH: $($paths.CURRENT_BRANCH)"
    Write-Output "HAS_GIT: $($paths.HAS_GIT)"
}
