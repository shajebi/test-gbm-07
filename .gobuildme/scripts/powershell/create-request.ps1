#!/usr/bin/env pwsh
# Purpose : Power the `/request` command for Windows/PowerShell environments.
# Why     : Aligns feature folder creation and metadata emission for teams using
#           PowerShell so the Spec-Driven workflow behaves identically across OSs.
# How     : Normalizes the raw request input, respects slug overrides, ensures
#           template files exist, then outputs structured metadata in JSON/text.
[CmdletBinding(PositionalBinding=$false)]
param(
  [switch]$Json,
  [string]$Template = "",
  [string]$BranchPrefix = "",
  [switch]$NoBranch,
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$RequestDescription
)
$ErrorActionPreference = 'Stop'

# CLI arguments override environment variables (used by lite/quickfix workflows)
# Note: Template path resolution is deferred until after gbmRoot is determined
# to correctly handle relative paths in monorepo setups (see below)
if ($BranchPrefix) {
  $env:GBM_BRANCH_PREFIX = $BranchPrefix
}

# Honor -NoBranch flag or GBM_SKIP_BRANCH env var (used by quickfix Option C)
if ($NoBranch -or $env:GBM_SKIP_BRANCH -eq "true") {
  $env:GBM_SKIP_BRANCH = "true"
}

# Extract --skip-setup-check BEFORE joining so it doesn't pollute the request
# description text.  Filtering here means $RequestDescription is clean and the
# flag can be checked independently via $skipSetupCheckFlag.
$skipSetupCheckFlag = $RequestDescription -contains '--skip-setup-check'
$RequestDescription = $RequestDescription | Where-Object { $_ -ne '--skip-setup-check' }

if (-not $RequestDescription -or $RequestDescription.Count -eq 0) {
  # Guard against empty invocations so callers know how to recover.
  Write-Error "Usage: ./create-request.ps1 [-Json] [-Template <path>] [-BranchPrefix <prefix>] [-NoBranch] [-SkipSetupCheck] <request description>"
  exit 1
}

$raw = ($RequestDescription -join ' ')
$raw = $raw -replace "\r", ''
$customSlug = $null
$keptLines = @()
foreach ($line in $raw -split "\n") {
  if ($line -match '^\s*(slug|branch)\s*[:=]\s*(.+)$') {
    $directiveValue = $matches[2].Trim()
    $directiveSlug = $null
    $directiveRemainder = ""
    if ($directiveValue -match '^\s*"([^"]+)"(.*)$') {
      $directiveSlug = $matches[1]
      $directiveRemainder = $matches[2].Trim()
    } elseif ($directiveValue -match "^\s*'([^']+)'(.*)$") {
      $directiveSlug = $matches[1]
      $directiveRemainder = $matches[2].Trim()
    } elseif ($directiveValue -match '^(\S+)(.*)$') {
      $directiveSlug = $matches[1]
      $directiveRemainder = $matches[2].Trim()
    }

    if (-not [string]::IsNullOrWhiteSpace($directiveSlug)) {
      $customSlug = $directiveSlug.Trim().Trim('"').Trim("'")
      if (-not [string]::IsNullOrWhiteSpace($directiveRemainder)) {
        $keptLines += $directiveRemainder
      }
      continue
    }

    $customSlug = $directiveValue.Trim().Trim('"').Trim("'")
  } else {
    $keptLines += $line
  }
}

$reqDesc = ($keptLines -join ' ').Trim()
if ([string]::IsNullOrWhiteSpace($reqDesc)) { $reqDesc = $raw.Trim() }

# Normalize / to -- for epic/slice format (backward compatibility)
if ($customSlug -and $customSlug.Contains('/')) {
  $originalSlug = $customSlug
  $customSlug = $customSlug.Replace('/', '--')
  Write-Host "📝 Slug normalized: $originalSlug → $customSlug" -ForegroundColor Cyan
}

. "$PSScriptRoot/common.ps1"
# Surface multi-root ambiguity early (advisory, non-blocking)
Invoke-RootAmbiguityWarning
# Use workspace-aware root resolution
$gbmRoot = Get-GoBuildMeRoot
$wsRoot = Get-WorkspaceRoot
$mode = Get-Mode

# Guard: Require GoBuildMe to be initialized
if (-not $gbmRoot) {
    $mode = Get-Mode
    if ($mode -eq "workspace") {
        Write-Error "ERROR: This repository has not been initialized with GoBuildMe."
        Write-Host "       Run 'gobuildme init .' in this repo first." -ForegroundColor Red
        Write-Host "       (Workspace root detected, but current repo lacks .gobuildme/)" -ForegroundColor Red
    } else {
        Write-Error "ERROR: GoBuildMe not initialized."
        Write-Host "       Run 'gobuildme init .' first." -ForegroundColor Red
    }
    exit 1
}

# =============================================================================
# V1: LOCAL BOOTSTRAP COMPLETION CHECK
# =============================================================================
$skipSetupCheck = ($env:GBM_SKIP_SETUP_CHECK -eq "true") -or $skipSetupCheckFlag

if (-not $skipSetupCheck) {
    $bootstrapStatus = Get-BootstrapStatus -GoBuildMeRoot $gbmRoot
    if ($bootstrapStatus -ne "complete") {
    $manifestPath = Join-Path $gbmRoot ".gobuildme/manifest.json"
        $setupGateMode = Read-SetupGateMode -ManifestPath $manifestPath

        if ($setupGateMode -eq "block") {
            Write-Host "❌ Bootstrap Required" -ForegroundColor Red
            Write-Host ""
            Write-Host "   Local project bootstrap is incomplete for this repo." -ForegroundColor Red
            Write-Host "   Bootstrap is required before creating requests (default: block; override via setup_gate_mode=warn|off in manifest)." -ForegroundColor Red
            Write-Host ""
            Write-Host "   Run: gobuildme init --here" -ForegroundColor Yellow
            Write-Host "   Or:  /gbm.setup   (compatibility repair)" -ForegroundColor Yellow
            Write-Host "   Then retry: /gbm.request" -ForegroundColor Yellow
            Write-Host ""
            Write-Host "   To skip this check: `$env:GBM_SKIP_SETUP_CHECK='true'" -ForegroundColor DarkGray
            exit 1
        } else {
            Write-Host "⚠️  Bootstrap Recommended" -ForegroundColor Yellow
            Write-Host ""
            Write-Host "   Local bootstrap is incomplete. For best results, refresh the repo bootstrap first." -ForegroundColor Yellow
            Write-Host "   Run: gobuildme init --here  (preferred) or /gbm.setup for compatibility repair." -ForegroundColor DarkGray
            Write-Host "   Continuing without bootstrap repair... (run /gbm.help getting-started for guidance)" -ForegroundColor DarkGray
            Write-Host ""
        }
    }
}

# Workspace/monorepo readiness preflight (advisory only for /request).
# Detect workflow mode from branch prefix or environment for diagnostic logging
$requestWorkflowMode = "full"
if ($env:GBM_BRANCH_PREFIX -and $env:GBM_BRANCH_PREFIX.StartsWith("quickfix")) {
    $requestWorkflowMode = "quickfix"
} elseif ($env:GBM_WORKFLOW_MODE -eq "lite") {
    $requestWorkflowMode = "lite"
} elseif ($env:GBM_WORKFLOW_MODE -eq "quickfix") {
    $requestWorkflowMode = "quickfix"
}
$workspaceReadiness = Join-Path $PSScriptRoot "check-workspace-readiness.ps1"
if (Test-Path $workspaceReadiness) {
    try {
        & $workspaceReadiness -WarnOnly -Mode $requestWorkflowMode
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Workspace readiness preflight failed unexpectedly; continuing (advisory for /gbm.request)."
        }
    } catch {
        Write-Warning "Workspace readiness preflight failed unexpectedly; continuing (advisory for /gbm.request)."
    }
}

# Resolve Template relative to gbmRoot for monorepo compatibility
# (Must be done before Set-Location changes working directory)
if ($Template) {
    if ($Template -like ".gobuildme/*") {
        # Relative path starting with .gobuildme/ - resolve relative to gbmRoot
        $env:GBM_REQUEST_TEMPLATE = Join-Path $gbmRoot $Template
    } elseif ([System.IO.Path]::IsPathRooted($Template)) {
        # Absolute path - use as-is
        $env:GBM_REQUEST_TEMPLATE = $Template
    } else {
        # Other relative path - resolve relative to gbmRoot
        $env:GBM_REQUEST_TEMPLATE = Join-Path $gbmRoot $Template
    }
}

# Set location to GBM_ROOT for feature artifact creation
Set-Location $gbmRoot
$branch = Get-CurrentBranch
$currentGitBranch = $branch
$needsNewBranch = $false
$branchCreationEnabled = $false
$protectedBranches = @('main', 'master', 'develop', 'dev', 'staging', 'production', 'prod')
$protectedBranch = $protectedBranches -contains $currentGitBranch
$featureName = $branch

# Only explicit branch-prefix callers (for example quickfix) create branches during
# request capture. Do not let ambient shell state ($env:GBM_BRANCH_PREFIX exported
# from a prior command/session) mutate normal /gbm.request behavior.
if ($BranchPrefix -and $env:GBM_SKIP_BRANCH -ne "true") {
  $branchCreationEnabled = $true
}

if ($customSlug) {
  $featureName = Normalize-Slug -Input $customSlug
}

if ($branchCreationEnabled) {
  if (-not $currentGitBranch.StartsWith($env:GBM_BRANCH_PREFIX)) {
    $needsNewBranch = $true
  }

  if ($featureName) {
    $effectiveBranchName = $featureName
    if ($env:GBM_BRANCH_PREFIX -and -not $effectiveBranchName.StartsWith($env:GBM_BRANCH_PREFIX)) {
      $effectiveBranchName = "$($env:GBM_BRANCH_PREFIX)$featureName"
    }
    if ($currentGitBranch.ToLowerInvariant() -ne $effectiveBranchName.ToLowerInvariant()) {
      $needsNewBranch = $true
    }
  }

  if (-not $needsNewBranch -and -not $customSlug) {
    $currentFeatureDir = Get-FeatureDir -FeatureName $currentGitBranch
    $currentRequest = Join-Path $currentFeatureDir 'request.md'
    if (Test-Path $currentRequest) {
      Write-Host "⚠️  Existing request.md found for branch '$currentGitBranch' - creating a new feature branch to avoid mixing requests." -ForegroundColor Yellow
      Write-Host "ℹ️  If you intended to reuse this branch, re-run with: slug: $currentGitBranch" -ForegroundColor Cyan
      $needsNewBranch = $true
    }
  }
}

if ($env:GBM_SKIP_BRANCH -eq "true") {
  Write-Host "ℹ️  Skipping branch creation (-NoBranch flag set), keeping git branch '$currentGitBranch'." -ForegroundColor Cyan
  $needsNewBranch = $false
}

if ($needsNewBranch) {
  Write-Host "ℹ️  Creating feature branch from '$currentGitBranch'..." -ForegroundColor Cyan

  # Apply branch prefix if set (used by quickfix workflow for "quickfix-" prefix)
  $effectiveSlug = $featureName
  if ($env:GBM_BRANCH_PREFIX) {
    if ($featureName -and -not $featureName.StartsWith($env:GBM_BRANCH_PREFIX)) {
      $effectiveSlug = "$($env:GBM_BRANCH_PREFIX)$featureName"
    }
    # If no custom slug, prefix will be applied to generated slug by create-new-feature.ps1
  }

  try {
    if ($effectiveSlug) {
      $jsonOutput = & "$PSScriptRoot/create-new-feature.ps1" -Json -Slug $effectiveSlug $reqDesc
    } else {
      $jsonOutput = & "$PSScriptRoot/create-new-feature.ps1" -Json $reqDesc
    }
    if (-not $jsonOutput) { throw "create-new-feature.ps1 returned empty output." }
    $json = $jsonOutput | ConvertFrom-Json
  } catch {
    throw "create-new-feature.ps1 failed: $_"
  }
  $newBranch = $json.BRANCH_NAME
  $deferred = $json.DEFER_FEATURE_DIR_CREATION

  if (-not $newBranch) {
    throw "Failed to parse new branch name from create-new-feature output."
  }

  # Skip verify/checkout when branch creation was deferred (cross-repo epic at workspace root)
  if ($deferred -eq $true -or $deferred -eq "true" -or $deferred -eq "True") {
    Write-Host "ℹ️  Branch creation deferred — cross-repo epic detected at workspace root." -ForegroundColor Cyan
  } else {
    # Only verify/checkout if we're in a git repo
    $isGitRepo = git rev-parse --is-inside-work-tree 2>$null
    if ($LASTEXITCODE -eq 0) {
      git rev-parse --verify $newBranch 2>$null | Out-Null
      if ($LASTEXITCODE -ne 0) {
        throw "New branch '$newBranch' not found after creation."
      }

      if (-not (git checkout $newBranch 2>$null)) {
        throw "Failed to switch to new branch '$newBranch'."
      }
      Write-Host "✅ Switched to feature branch: $newBranch" -ForegroundColor Green
    } else {
      Write-Host "ℹ️  Non-git mode: using feature name '$newBranch'" -ForegroundColor Cyan
    }
  }

$branch = $newBranch
}

if (-not $needsNewBranch) {
  if ($customSlug) {
    $branch = $featureName
  } elseif ([string]::IsNullOrWhiteSpace($currentGitBranch)) {
    $branch = Get-FeatureSlugFromRequest -Description $reqDesc -Fallback "feature"
  } elseif ($protectedBranch) {
    $branch = Get-FeatureSlugFromRequest -Description $reqDesc -Fallback "feature"
  } else {
    $currentFeatureDir = Get-FeatureDir -FeatureName $currentGitBranch
    $currentRequest = Join-Path $currentFeatureDir 'request.md'
    if (Test-Path $currentRequest) {
      $branch = Get-FeatureSlugFromRequest -Description $reqDesc -Fallback "$currentGitBranch-request"
    } else {
      $branch = $currentGitBranch
    }
  }

  if ($currentGitBranch -ne $branch) {
    Write-Host "ℹ️  Request phase keeps git branch '$currentGitBranch'; using feature slug '$branch'." -ForegroundColor Cyan
  }
}

# Use new workspace-aware Get-FeatureDir signature
$featureDir = Get-FeatureDir -FeatureName $branch
$deferFeatureDirCreation = $false
if ($mode -eq "workspace" -and $branch -like '*--*' -and $gbmRoot -eq $wsRoot) {
  $epicRaw = ($branch -split '--', 2)[0]
  $epic = Normalize-Slug -Input $epicRaw
  $registry = Join-Path $wsRoot ".gobuildme/specs/epics/$epic/slice-registry.yaml"
  if (Test-Path $registry) {
    $regMode = Get-YamlValue -File $registry -Key "mode"
    if ($regMode -eq "cross_repo" -or [string]::IsNullOrWhiteSpace($regMode)) {
      $deferFeatureDirCreation = $true
    }
  } else {
    # No registry yet at workspace root + epic slice -> assume cross_repo until created in repo
    $deferFeatureDirCreation = $true
  }
}

$requestFile = Join-Path $featureDir 'request.md'
if ($deferFeatureDirCreation) {
  Write-Warning "Workspace root + epic slice detected. Skipping feature dir creation."
  Write-Warning "If the target repo is missing, acquire it first with: gobuildme workspace clone <repo-ref>... --init-new"
  Write-Warning "From a standalone repo or unresolved bootstrap root, use: gobuildme workspace clone <repo-ref>... --bootstrap-here --init-new"
  Write-Warning "Then cd into the target repo and run /gbm.request to create slice artifacts."
} else {
  New-Item -ItemType Directory -Path $featureDir -Force | Out-Null
  if (-not (Test-Path $requestFile)) {
    # Check for template override via environment variable (used by lite/quickfix workflows)
    if ($env:GBM_REQUEST_TEMPLATE -and (Test-Path $env:GBM_REQUEST_TEMPLATE)) {
      $tpl = $env:GBM_REQUEST_TEMPLATE
    } else {
      # Use GBM_ROOT for template location (workspace-aware)
      $tpl = Join-Path $gbmRoot '.gobuildme/templates/request-template.md'
      if (-not (Test-Path $tpl)) { $tpl = Join-Path $gbmRoot 'templates/request-template.md' }
    }
    if (Test-Path $tpl) { Copy-Item $tpl $requestFile -Force } else { Set-Content -Path $requestFile -Value "# Request`n`n> Describe the user request, context, and open questions." }
  }
}

# Note: this script only returns the spec.md path. /gbm.request may seed the
# prospective spec artifact later in the command flow.
$specFile = Join-Path $featureDir 'spec.md'

if (-not $deferFeatureDirCreation) {
  Ensure-DefaultTargetingArtifacts -FeatureDir $featureDir -ProjectRoot $gbmRoot -FeatureSlug $branch -DeploymentMode $mode
}

if ($Json) {
  # Include workspace-aware roots in JSON output
  $constPath = Get-ConstitutionPath
  $archDirs = Get-ArchitectureDirs
  $archDirsStr = if ($archDirs) { $archDirs -join [System.IO.Path]::PathSeparator } else { "" }
  [PSCustomObject]@{
    WORKSPACE_ROOT=$wsRoot
    GBM_ROOT=$gbmRoot
    CONSTITUTION_PATH=$constPath
    ARCHITECTURE_DIRS=$archDirsStr
    MODE=$mode
    BRANCH_NAME=$branch
    CURRENT_GIT_BRANCH=$currentGitBranch
    REQUEST_FILE=$requestFile
    SPEC_FILE=$specFile
    FEATURE_DIR=$featureDir
    DEFER_FEATURE_DIR_CREATION=$deferFeatureDirCreation
  } | ConvertTo-Json -Compress
} else {
  Write-Output "WORKSPACE_ROOT: $(Get-WorkspaceRoot)"
  Write-Output "GBM_ROOT: $gbmRoot"
  Write-Output "MODE: $mode"
  Write-Output "BRANCH_NAME: $branch"
  Write-Output "REQUEST_FILE: $requestFile"
  Write-Output "SPEC_FILE: $specFile"
  Write-Output "FEATURE_DIR: $featureDir"
  Write-Output "DEFER_FEATURE_DIR_CREATION: $deferFeatureDirCreation"
}
