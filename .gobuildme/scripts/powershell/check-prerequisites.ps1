#!/usr/bin/env pwsh

# Purpose : Validate required artifacts before advancing SDD stages.
# Why     : Prevents Windows workflows from skipping plan/tasks prerequisites.
# How     : Loads feature paths, validates file presence, and can emit JSON summaries.

# Consolidated prerequisite checking script (PowerShell)
#
# This script provides unified prerequisite checking for Spec-Driven Development workflow.
# It replaces the functionality previously spread across multiple scripts.
#
# Usage: ./check-prerequisites.ps1 [OPTIONS]
#
# OPTIONS:
#   -Json               Output in JSON format
#   -RequireTasks       Require tasks.md to exist (for implementation phase)
#   -IncludeTasks       Include tasks.md in AVAILABLE_DOCS list
#   -PathsOnly          Only output path variables (no validation)
#   -SkipBranchCheck    Skip feature branch validation (project-level operations)
#   -RequireDesignQuality
#                      Require design-quality approval (full blocks, lite warns)
#   -RequirePlanQuality
#                      Require plan-checker.json (passed/failed) and the no-code rule for plan.md
#   -RequireRuntimeReady
#                      Require observed implementation runtime preflight before continuing
#   -Help, -h           Show help message

[CmdletBinding()]
param(
    [switch]$Json,
    [switch]$RequireTasks,
    [switch]$IncludeTasks,
    [switch]$PathsOnly,
    [switch]$SkipBranchCheck,
    [switch]$RequireDesignQuality,
    [switch]$RequirePlanQuality,
    [switch]$RequireRuntimeReady,
    [switch]$Help
)

$ErrorActionPreference = 'Stop'

# Show help if requested
if ($Help) {
    Write-Output @"
Usage: check-prerequisites.ps1 [OPTIONS]

Consolidated prerequisite checking for Spec-Driven Development workflow.

OPTIONS:
  -Json               Output in JSON format
  -RequireTasks       Require tasks.md to exist (for implementation phase)
  -IncludeTasks       Include tasks.md in AVAILABLE_DOCS list
  -PathsOnly          Only output path variables (no prerequisite validation)
  -SkipBranchCheck    Skip feature branch validation (for project-level operations)
  -RequireDesignQuality
                     Require design-quality approval before continuing (full mode blocks)
  -RequirePlanQuality
                     Require plan-checker.json (passed/failed) and the no-code rule for plan.md
  -RequireRuntimeReady
                     Require observed implementation runtime preflight before continuing
  -Help, -h           Show this help message

EXAMPLES:
  # Check task prerequisites (plan.md required)
  .\check-prerequisites.ps1 -Json

  # Check implementation prerequisites (plan.md + tasks.md required)
  .\check-prerequisites.ps1 -Json -RequireTasks -IncludeTasks

  # Check implementation prerequisites plus runtime readiness
  .\check-prerequisites.ps1 -Json -RequireTasks -IncludeTasks -RequireRuntimeReady

  # Get feature paths only (no validation)
  .\check-prerequisites.ps1 -PathsOnly

"@
    exit 0
}

# Source common functions
. "$PSScriptRoot/common.ps1"

# Get feature paths and validate branch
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

# Only check feature branch if not explicitly skipped
if (-not $SkipBranchCheck) {
    if (-not (Test-FeatureBranch -Branch $paths.CURRENT_BRANCH -HasGit:$paths.HAS_GIT)) {
        exit 1
    }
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

# Skills manifest path and freshness check
$ManifestPath = Join-Path $paths.GBM_ROOT ".gobuildme\skills-registry.json"
if (Test-Path $ManifestPath) {
    $ManifestFresh = (Invoke-GoBuildMePython -c @"
from gobuildme_cli.harness.skills import check_freshness
from gobuildme_cli.core.roots import get_gobuildme_root
r = get_gobuildme_root()
print('true' if r and all(check_freshness(str(r)).values()) else 'false')
"@ 2>$null | Out-String).Trim()
    if (-not $ManifestFresh) { $ManifestFresh = "false" }
} else {
    $ManifestFresh = "false"
}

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

# Resolve context budget (dependency repos + trimming)
$ctxBudget = Resolve-ContextBudget -Repos @($workspaceRepos | Where-Object { $_ }) -WorkspaceRoot $paths.WORKSPACE_ROOT

# If paths-only mode, output paths and exit (support combined -Json -PathsOnly)
if ($PathsOnly) {
    if ($Json) {
        [PSCustomObject]@{
            REPO_ROOT            = $paths.REPO_ROOT
            BRANCH               = $paths.CURRENT_BRANCH
            FEATURE_DIR          = $paths.FEATURE_DIR
            FEATURE_SPEC         = $paths.FEATURE_SPEC
            IMPL_PLAN            = $paths.IMPL_PLAN
            TASKS                = $paths.TASKS
            GBM_ROOT             = $paths.GBM_ROOT
            WORKSPACE_ROOT       = $paths.WORKSPACE_ROOT
            CONSTITUTION_PATH    = $paths.CONSTITUTION_PATH
            ARCHITECTURE_DIRS    = $paths.ARCHITECTURE_DIRS
            MODE                 = $paths.MODE
            SKILLS_MANIFEST_PATH = $ManifestPath
            MANIFEST_FRESH       = $ManifestFresh
            SKILLS_DIR           = $SkillsDir
            workspace_repos      = $workspaceRepos
            context_scope        = [ordered]@{
                repos            = $ctxBudget.repos
                dependency_repos = $ctxBudget.dependency_repos
                total_repos      = $ctxBudget.total_repos
            }
            truncated            = $ctxBudget.truncated
            dropped_repos        = $ctxBudget.dropped_repos
        } | ConvertTo-Json -Compress
    } else {
        Write-Output "REPO_ROOT: $($paths.REPO_ROOT)"
        Write-Output "BRANCH: $($paths.CURRENT_BRANCH)"
        Write-Output "FEATURE_DIR: $($paths.FEATURE_DIR)"
        Write-Output "FEATURE_SPEC: $($paths.FEATURE_SPEC)"
        Write-Output "IMPL_PLAN: $($paths.IMPL_PLAN)"
        Write-Output "TASKS: $($paths.TASKS)"
        Write-Output "GBM_ROOT: $($paths.GBM_ROOT)"
        Write-Output "WORKSPACE_ROOT: $($paths.WORKSPACE_ROOT)"
        Write-Output "CONSTITUTION_PATH: $($paths.CONSTITUTION_PATH)"
        Write-Output "ARCHITECTURE_DIRS: $($paths.ARCHITECTURE_DIRS)"
        Write-Output "MODE: $($paths.MODE)"
    }
    exit 0
}

# Validate required directories and files
if (-not (Test-Path $paths.FEATURE_DIR -PathType Container)) {
    Write-Output "ERROR: Feature directory not found: $($paths.FEATURE_DIR)"
    Write-Output "Run /specify first to create the feature structure."
    exit 1
}

if (-not (Test-Path $paths.IMPL_PLAN -PathType Leaf)) {
    Write-Output "ERROR: plan.md not found in $($paths.FEATURE_DIR)"
    Write-Output "Run /plan first to create the implementation plan."
    exit 1
}

# Optional design-quality gate (used by /gbm.tasks to enforce pre-plan design checks).
if ($RequireDesignQuality) {
    $designQualityPath = Join-Path $paths.FEATURE_DIR "validation/design-quality.json"
    if (-not (Test-Path $designQualityPath -PathType Leaf)) {
        Write-Output "ERROR: design-quality report not found: $designQualityPath"
        Write-Output "Run: gobuildme harness design-quality `"$($paths.CURRENT_BRANCH)`" --mode full --enforcement enforce --json"
        exit 1
    }

    $designStatus = ""
    try {
        $designPayload = Get-Content $designQualityPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        $designStatus = "$($designPayload.status)".ToLower().Trim()
    } catch {
        $designStatus = ""
    }

    $workflowMode = "$workflowModeResolved".ToLower().Trim()
    if (-not $workflowMode) { $workflowMode = "full" }

    if ($designStatus -eq "design_needs_revision") {
        if ($workflowMode -eq "full" -or $workflowMode -eq "lite") {
            Write-Output "ERROR: Design quality gate blocked for $workflowMode mode (DESIGN_NEEDS_REVISION)."
            Write-Output "Resolve: $designQualityPath"
            Write-Output "Re-run: gobuildme harness design-quality `"$($paths.CURRENT_BRANCH)`" --mode $workflowMode --enforcement enforce --json"
            exit 1
        }
    }
}

# Optional plan-quality gate: checker status + no-code rule (used by /gbm.tasks).
if ($RequirePlanQuality -and (Test-Path $paths.IMPL_PLAN -PathType Leaf)) {
    $planQualityGate = Read-WorkflowEnforcementValue "plan_quality_gate" "warn"
    if ($planQualityGate -eq "off") {
        # gate disabled — skip all plan quality checks
    } else {
    $workflowModePQ = "$workflowModeResolved".ToLower().Trim()
    if (-not $workflowModePQ) { $workflowModePQ = "full" }

    $planCheckerPath = Join-Path $paths.FEATURE_DIR "validation/plan-checker.json"
    $hasPlanChecker = Test-Path $planCheckerPath -PathType Leaf
    if (-not $hasPlanChecker) {
        if ($workflowModePQ -eq "full") {
            Write-Output "ERROR: plan-checker report not found: $planCheckerPath"
            Write-Output "Run: /gbm.plan (complete gbm-plan-review checker loop) and retry /gbm.tasks"
            exit 1
        } elseif ($workflowModePQ -eq "lite") {
            Write-Output "ERROR: plan-checker report not found: $planCheckerPath"
            Write-Output "Run: /gbm.lite.plan (complete strict-lite plan checker loop) and retry the next lite step"
            exit 1
        } else {
            Write-Warning "plan-checker report not found: $planCheckerPath (non-blocking in $workflowModePQ mode). Run /gbm.plan for stronger gate confidence."
        }
    }

    $verifySkillScript = Join-Path $PSScriptRoot "verify-skill-receipts.ps1"
    if (Test-Path $verifySkillScript -PathType Leaf) {
        try {
            & $verifySkillScript `
                --feature-dir $paths.FEATURE_DIR `
                --command "gbm.plan" `
                --required-skill "gbm-design-quality" `
                --required-skill "gbm-plan-review" `
                --recommended-skill "gbm-agentd-memory" `
                --recommended-skill "gbm-research-codebase" `
                --recommended-skill "gbm-research" `
                --json *> $null
            if ($LASTEXITCODE -ne 0) { throw "verify-failed" }
        } catch {
            if ($workflowModePQ -eq "full") {
                Write-Output "ERROR: plan skill receipt verification failed for full mode."
                Write-Output "Resolve: $(Join-Path $paths.FEATURE_DIR 'validation/plan-skills.json')"
                Write-Output "Re-run: /gbm.plan"
                exit 1
            } elseif ($workflowModePQ -eq "lite") {
                Write-Output "ERROR: plan skill receipt verification failed for strict-lite mode."
                Write-Output "Resolve: $(Join-Path $paths.FEATURE_DIR 'validation/plan-skills.json')"
                Write-Output "Re-run: /gbm.lite.plan"
                exit 1
            } else {
                Write-Warning "plan skill receipt verification failed (non-blocking in $workflowModePQ mode). See: $(Join-Path $paths.FEATURE_DIR 'validation/plan-skills.json')"
            }
        }
    }

    if ($hasPlanChecker) {
        $planCheckerStatus = ""
        try {
            $planCheckerPayload = Get-Content $planCheckerPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            $planCheckerStatus = "$($planCheckerPayload.status)".ToLower().Trim()
        } catch {
            $planCheckerStatus = ""
        }

        if ($planCheckerStatus -eq "failed") {
            if ($workflowModePQ -eq "full") {
                Write-Output "ERROR: Plan checker gate blocked for full mode (status=failed)."
                Write-Output "Resolve: $planCheckerPath"
                Write-Output "Re-run: /gbm.plan"
                exit 1
            } elseif ($workflowModePQ -eq "lite") {
                Write-Output "ERROR: Plan checker gate blocked for strict-lite mode (status=failed)."
                Write-Output "Resolve: $planCheckerPath"
                Write-Output "Re-run: /gbm.lite.plan"
                exit 1
            }
        } elseif ($planCheckerStatus -ne "passed") {
            if ($workflowModePQ -eq "full") {
                Write-Output "ERROR: Plan checker status is invalid ('$planCheckerStatus'). Expected passed|failed."
                Write-Output "Resolve: $planCheckerPath"
                exit 1
            } elseif ($workflowModePQ -eq "lite") {
                Write-Output "ERROR: Plan checker status is invalid ('$planCheckerStatus'). Expected passed|failed."
                Write-Output "Resolve: $planCheckerPath"
                Write-Output "Re-run: /gbm.lite.plan"
                exit 1
            } else {
                Write-Warning "Plan checker status is invalid ('$planCheckerStatus'). Expected passed|failed. See: $planCheckerPath"
            }
        }
    }

    $planContent = Get-Content $paths.IMPL_PLAN -Encoding UTF8

    # No-code rule: flag any fenced code block body > 8 lines (signature/schema threshold)
    $inBlock = $false
    $blockLines = 0
    $codeBlockViolation = $false
    foreach ($line in $planContent) {
        if ($line -match '^\s*```') {
            if ($inBlock) {
                if ($blockLines -gt 8) { $codeBlockViolation = $true }
                $inBlock = $false
                $blockLines = 0
            } else {
                $inBlock = $true
                $blockLines = 0
            }
        } elseif ($inBlock) {
            $blockLines++
        }
    }

    if ($codeBlockViolation) {
        $pqMsg2 = "plan.md contains a code block > 8 lines. Replace code bodies with signatures or pseudo-code."
        if ($planQualityGate -eq "block") {
            Write-Output "ERROR: Plan quality gate blocked: $pqMsg2"
            exit 1
        } else {
            Write-Warning $pqMsg2
        }
    }
    } # end: plan_quality_gate != off
}

# Check for tasks.md if required
if ($RequireTasks -and -not (Test-Path $paths.TASKS -PathType Leaf)) {
    Write-Output "ERROR: tasks.md not found in $($paths.FEATURE_DIR)"
    Write-Output "Run /tasks first to create the task list."
    exit 1
}

$runtimePreflight = $null
if ($RequireRuntimeReady) {
    $runtimeScript = Join-Path $PSScriptRoot ".." "runtime-preflight.py"
    if (-not (Test-Path $runtimeScript -PathType Leaf)) {
        Write-Output "ERROR: runtime-preflight helper not found: $runtimeScript"
        exit 1
    }

    $runtimeOutput = (Invoke-GoBuildMePython $runtimeScript "--feature-dir" $paths.FEATURE_DIR "--write-artifact" "--json" 2>$null | Out-String).Trim()
    $runtimeExit = $LASTEXITCODE
    if (-not $runtimeOutput) {
        Write-Output "ERROR: runtime preflight did not produce output"
        Write-Output "Resolve: $(Join-Path $paths.FEATURE_DIR 'validation/runtime-preflight.json')"
        exit 1
    }

    try {
        $runtimePreflight = $runtimeOutput | ConvertFrom-Json -ErrorAction Stop
    } catch {
        Write-Output "ERROR: runtime preflight returned invalid JSON"
        Write-Output "Resolve: $(Join-Path $paths.FEATURE_DIR 'validation/runtime-preflight.json')"
        exit 1
    }

    if ($runtimeExit -ne 0) {
        Write-Output "ERROR: implementation runtime preflight found checked missing resources."
        Write-Output "Resolve: $(Join-Path $paths.FEATURE_DIR 'validation/runtime-preflight.json')"
        foreach ($blocker in @($runtimePreflight.blockers)) {
            $message = "$($blocker.message)".Trim()
            if ($message) {
                Write-Output "- $message"
            }
        }
        exit 1
    }
}

# Build list of available documents
$docs = @()

# Always check these optional docs
if (Test-Path $paths.RESEARCH) { $docs += 'research.md' }
if (Test-Path $paths.DATA_MODEL) { $docs += 'data-model.md' }

# Check contracts directory (only if it exists and has files)
if ((Test-Path $paths.CONTRACTS_DIR) -and (Get-ChildItem -Path $paths.CONTRACTS_DIR -ErrorAction SilentlyContinue | Select-Object -First 1)) { 
    $docs += 'contracts/' 
}

if (Test-Path $paths.QUICKSTART) { $docs += 'quickstart.md' }

# Include tasks.md if requested and it exists
if ($IncludeTasks -and (Test-Path $paths.TASKS)) { 
    $docs += 'tasks.md' 
}

# Output results
if ($Json) {
    # JSON output - includes workspace-aware paths
    [PSCustomObject]@{
        FEATURE_DIR          = $paths.FEATURE_DIR
        AVAILABLE_DOCS       = $docs
        GBM_ROOT             = $paths.GBM_ROOT
        WORKSPACE_ROOT       = $paths.WORKSPACE_ROOT
        CONSTITUTION_PATH    = $paths.CONSTITUTION_PATH
        ARCHITECTURE_DIRS    = $paths.ARCHITECTURE_DIRS
        MODE                 = $paths.MODE
        BRANCH               = $paths.CURRENT_BRANCH
        SKILLS_MANIFEST_PATH = $ManifestPath
        MANIFEST_FRESH       = $ManifestFresh
        SKILLS_DIR           = $SkillsDir
        workspace_repos      = $workspaceRepos
        context_scope        = [ordered]@{
            repos            = $ctxBudget.repos
            dependency_repos = $ctxBudget.dependency_repos
            total_repos      = $ctxBudget.total_repos
        }
        truncated            = $ctxBudget.truncated
        dropped_repos        = $ctxBudget.dropped_repos
        runtime_preflight    = $runtimePreflight
    } | ConvertTo-Json -Compress
} else {
    # Text output
    Write-Output "FEATURE_DIR:$($paths.FEATURE_DIR)"
    Write-Output "AVAILABLE_DOCS:"
    
    # Show status of each potential document
    Test-FileExists -Path $paths.RESEARCH -Description 'research.md' | Out-Null
    Test-FileExists -Path $paths.DATA_MODEL -Description 'data-model.md' | Out-Null
    Test-DirHasFiles -Path $paths.CONTRACTS_DIR -Description 'contracts/' | Out-Null
    Test-FileExists -Path $paths.QUICKSTART -Description 'quickstart.md' | Out-Null
    
    if ($IncludeTasks) {
        Test-FileExists -Path $paths.TASKS -Description 'tasks.md' | Out-Null
    }
    if ($RequireRuntimeReady) {
        Write-Output "RUNTIME_PREFLIGHT: $(Join-Path $paths.FEATURE_DIR 'validation/runtime-preflight.json')"
    }
}
