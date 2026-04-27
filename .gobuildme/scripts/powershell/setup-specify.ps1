#!/usr/bin/env pwsh
# Purpose : Prepare the `/specify` phase for PowerShell users.
# Why     : Respects existing requests and seeds spec templates without relying on bash.
# How     : Detects/reuses feature folders, copies spec templates, and outputs file paths.

[CmdletBinding()]
param(
  [switch]$Json,
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$FeatureDescription
)
$ErrorActionPreference = 'Stop'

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
                Write-Error "❌ Bootstrap Required`n`n   Local project bootstrap is incomplete.`n   Run: gobuildme init --here`n   Or:  /gbm.setup   (compatibility repair)`n   Then retry /gbm.specify`n   To skip: set GBM_SKIP_SETUP_CHECK=true"
                exit 1
            } elseif ($_setupGateMode -ne "off") {
                Write-Warning "⚠️  Bootstrap Recommended: run gobuildme init --here first for best results."
            }
        }
    }
}

# Resolve workflow mode (full/lite/quickfix) for readiness gate.
$workflowModeResolved = "full"
$modeScript = Join-Path $PSScriptRoot "get-feature-mode.ps1"
if (Test-Path $modeScript -PathType Leaf) {
    try {
        $detectedMode = (& $modeScript 2>$null)
        if ($detectedMode -in @("full", "lite", "quickfix")) {
            $workflowModeResolved = $detectedMode
        }
    } catch {}
}

# Workspace/monorepo readiness preflight (blocking for /specify).
$workspaceReadiness = Join-Path $PSScriptRoot "check-workspace-readiness.ps1"
if (Test-Path $workspaceReadiness) {
    try {
        & $workspaceReadiness -Mode $workflowModeResolved
        if ($LASTEXITCODE -ne 0) {
            Write-Error "❌ Workspace readiness check failed. Resolve workspace/epic consistency before running /gbm.specify."
            exit 1
        }
    } catch {
        Write-Error "❌ Workspace readiness check failed. Resolve workspace/epic consistency before running /gbm.specify."
        exit 1
    }
}

$repoRoot = Get-RepoRoot
Set-Location $repoRoot
$current = Get-CurrentBranch
$specsDir = Get-SpecsRoot -RepoRoot $repoRoot
New-Item -ItemType Directory -Path $specsDir -Force | Out-Null

function Test-SpecMissingOrEmpty {
  param([string]$Path)
  if (-not (Test-Path $Path)) { return $true }
  $content = Get-Content -Path $Path -Raw -ErrorAction SilentlyContinue
  if (-not $content) { return $true }
  if ($content -match '\S') { return $false } else { return $true }
}

# Returns $true when spec.md is missing, whitespace-only, or has artifact_type: spec
# (prospective artifact from /gbm.request — not yet specified).
# Used by Find-ReusableFeature to find valid resume targets for /gbm.specify.
function Test-SpecNotYetSpecified {
  param([string]$Path)
  if (-not (Test-Path $Path)) { return $true }
  $content = Get-Content -Path $Path -Raw -ErrorAction SilentlyContinue
  if (-not $content) { return $true }
  if ($content -notmatch '\S') { return $true }
  # Match artifact_type: spec in unquoted, "spec", or 'spec' forms (handles indentation under metadata:)
  if ($content -match '(?m)^\s*artifact_type:\s*("spec"|''spec''|spec)\s*$') { return $true }
  return $false
}

function Find-ReusableFeature {
  $candidate = $null
  $latest = Get-Date 0
  $dirs = Get-AllFeatureDirs -RepoRoot $repoRoot
  $modeScript = Join-Path $PSScriptRoot "get-feature-mode.ps1"
  foreach ($dir in $dirs) {
    if (-not (Test-Path $dir -PathType Container)) { continue }
    $requestFile = Join-Path $dir 'request.md'
    $specFile = Join-Path $dir 'spec.md'
    if ((Test-Path $requestFile) -and (Test-SpecNotYetSpecified $specFile)) {
      # Exclude lite/quickfix features — they are not valid specify targets.
      # Use shared mode resolver to avoid script-level mode parsing drift.
      if (Test-Path $modeScript) {
        $detectedMode = & $modeScript -FeatureDir $dir 2>$null
        if ($detectedMode -in @("lite", "quickfix")) { continue }
      }
      $mtime = (Get-Item $requestFile).LastWriteTime
      if ($mtime -gt $latest) {
        $latest = $mtime
        $candidate = $dir
      }
    }
  }
  return $candidate
}

# Prefer current feature branch when on one (check if feature directory exists)
$branch = $current
$featureDirFromBranch = Get-FeatureDir -RepoRoot $repoRoot -Branch $branch
$mode = Get-Mode
$gbmRoot = Get-GoBuildMeRoot
$wsRoot = Get-WorkspaceRoot
if ($mode -eq "workspace" -and $branch -like '*--*' -and $gbmRoot -eq $wsRoot) {
  throw "Workspace root + epic slice detected. If the target repo is missing, acquire it first with: gobuildme workspace clone <repo-ref>... --init-new. From a standalone repo or unresolved bootstrap root, use: gobuildme workspace clone <repo-ref>... --bootstrap-here --init-new. Then cd into the target repo and re-run /gbm.request to create slice artifacts."
}
if (-not (Test-Path $featureDirFromBranch -PathType Container)) {
  # Not on a feature branch with existing specs; try to reuse latest request-only folder
  $reuseDir = Find-ReusableFeature
  if ($reuseDir) {
    $epicsRoot = Join-Path $specsDir "epics"
    if ($reuseDir.StartsWith($epicsRoot)) {
      $slice = Split-Path $reuseDir -Leaf
      $epic = Split-Path (Split-Path $reuseDir -Parent) -Leaf
      $branch = "$epic--$slice"
    } else {
      $branch = Split-Path $reuseDir -Leaf
    }
  } else {
    # No reusable folder; create new feature via existing generator
    $argsJoined = ($FeatureDescription -join ' ')
    try {
      $jsonOutput = & "$PSScriptRoot/create-new-feature.ps1" -Json $argsJoined
      if (-not $jsonOutput) { throw "create-new-feature.ps1 returned empty output." }
      $o = $jsonOutput | ConvertFrom-Json
    } catch {
      throw "create-new-feature.ps1 failed: $_"
    }
    $newBranch = $o.BRANCH_NAME
    $deferCreation = $o.DEFER_FEATURE_DIR_CREATION
    if (-not $newBranch) { throw "Failed to parse new branch name from create-new-feature output." }
    if ($deferCreation -eq $true) {
      throw "Workspace root + epic slice detected. Feature directory was not created. If the target repo is missing, acquire it first with: gobuildme workspace clone <repo-ref>... --init-new. From a standalone repo or unresolved bootstrap root, use: gobuildme workspace clone <repo-ref>... --bootstrap-here --init-new. Then cd into the target repo and re-run /gbm.request to create slice artifacts."
    }
    # Only verify/checkout if we're in a git repo
    $isGitRepo = git rev-parse --is-inside-work-tree 2>$null
    if ($LASTEXITCODE -eq 0) {
      git rev-parse --verify $newBranch 2>$null | Out-Null
      if ($LASTEXITCODE -ne 0) { throw "New branch '$newBranch' not found after creation." }
      if (-not (git checkout $newBranch 2>$null)) { throw "Failed to switch to new branch '$newBranch'." }
    }
    if ($Json) { $jsonOutput; exit 0 }
    Write-Output "BRANCH_NAME: $($o.BRANCH_NAME)"
    Write-Output "SPEC_FILE: $($o.SPEC_FILE)"
    Write-Output "REQUEST_FILE: $($o.REQUEST_FILE)"
    Write-Output "FEATURE_DIR: $($o.FEATURE_DIR)"
    exit 0
  }
}

$featureDir = Get-FeatureDir -RepoRoot $repoRoot -Branch $branch
New-Item -ItemType Directory -Path $featureDir -Force | Out-Null
$requestFile = Join-Path $featureDir 'request.md'
$specFile = Join-Path $featureDir 'spec.md'

# Ensure spec.md exists when missing/empty; seed from template
if (Test-SpecMissingOrEmpty $specFile) {
  $tpl = Join-Path $repoRoot '.gobuildme/templates/spec-template.md'
  if (-not (Test-Path $tpl)) { $tpl = Join-Path $repoRoot 'templates/spec-template.md' }
  if (Test-Path $tpl) { Copy-Item $tpl $specFile -Force } else { New-Item -ItemType File -Path $specFile | Out-Null }
}

$archScript = Join-Path $PSScriptRoot 'analyze-architecture.ps1'
if ((Test-Path $archScript) -and (Test-ArchitectureBaselineRequired -Root $gbmRoot)) {
  # Only run if we're on a feature branch (check if feature directory exists)
  if (Test-Path $featureDir -PathType Container) {
    # Switch to the feature branch if not already on it
    $currentBranchCheck = Get-CurrentBranch
    if ($currentBranchCheck -ne $branch) {
      git checkout $branch *>$null
    }

    # Run architecture analysis
    try {
      & $archScript *>$null
    } catch {
      # Ignore errors in architecture analysis to not block specification creation
    }

    # Switch back to original branch if needed
    if ($currentBranchCheck -ne $branch) {
      git checkout $currentBranchCheck *>$null
    }
  }
} elseif (Test-Path $archScript) {
  Write-Host "Skipping architecture analysis (greenfield repo without source/manifests)" -ForegroundColor Yellow
}

# Get agent-specific skills directory
$SkillsDir = ".claude/skills"
try {
    $agentManifest = Join-Path $gbmRoot ".gobuildme\manifest.json"
    if (Test-Path $agentManifest) {
        $agentData = Get-Content $agentManifest -Raw | ConvertFrom-Json
        if ($agentData.agent -eq "auggie") { $SkillsDir = ".augment/skills" }
    }
} catch {}

Ensure-DefaultTargetingArtifacts -FeatureDir $featureDir -ProjectRoot $gbmRoot -FeatureSlug $branch -DeploymentMode $mode

if ($Json) {
  [PSCustomObject]@{ BRANCH_NAME=$branch; SPEC_FILE=$specFile; REQUEST_FILE=$requestFile; FEATURE_DIR=$featureDir; SKILLS_DIR=$SkillsDir } | ConvertTo-Json -Compress
} else {
  Write-Output "BRANCH_NAME: $branch"
  Write-Output "SPEC_FILE: $specFile"
  Write-Output "REQUEST_FILE: $requestFile"
  Write-Output "FEATURE_DIR: $featureDir"
  Write-Output "SKILLS_DIR: $SkillsDir"
}
