<#
.SYNOPSIS
    Validate prerequisites and load context for /gbm.iterate (scope change).

.DESCRIPTION
    Validates request.md exists, checks branch, loads artifact state, outputs JSON.

.EXAMPLE
    .\iterate-context.ps1
#>

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# Source common functions
. "$ScriptDir\common.ps1"

# Get GBM root and workspace root
$gbmRoot = Get-GoBuildMeRoot
$workspaceRoot = Get-WorkspaceRoot
$branch = Get-CurrentBranch
$mode = Get-Mode

# Check for protected branch — block for iterate
$protectedBranches = @("main", "master", "develop", "dev", "staging", "production", "prod")
if ($protectedBranches -contains $branch) {
    [ordered]@{ error = "Cannot iterate on protected branch $branch. Switch to a feature branch first." } | ConvertTo-Json -Compress
    exit 0
}

$warning = ""

# Resolve feature directory
$featureDir = Get-FeatureDir -FeatureName $branch

# Validate request.md exists
$requestFile = Join-Path $featureDir "request.md"
if (-not (Test-Path $featureDir -PathType Container) -or -not (Test-Path $requestFile)) {
    [ordered]@{ error = "No feature found for branch $branch. Run /gbm.request first." } | ConvertTo-Json -Compress
    exit 0
}

# Check workflow mode
$workflowMode = "full"
try {
    $modeScript = Join-Path $ScriptDir "get-feature-mode.ps1"
    if (Test-Path $modeScript) {
        $detectedMode = & $modeScript -FeatureDir $featureDir 2>$null
        if ($detectedMode -in @("lite", "full", "quickfix")) {
            $workflowMode = $detectedMode
        }
    }
} catch {
    $workflowMode = "full"
}

# Artifact existence
$tasksFile = Join-Path $featureDir "tasks.md"
$verificationMatrix = Join-Path $featureDir "verification/verification-matrix.json"
$scopeJson = Join-Path $featureDir "scope.json"

$hasRequest = $true
$hasSpec = Test-Path (Join-Path $featureDir "spec.md")
$hasPlan = Test-Path (Join-Path $featureDir "plan.md")
$hasTasks = Test-Path $tasksFile
$hasScope = Test-Path $scopeJson
$hasVerification = Test-Path $verificationMatrix

# Task counting
$total = 0; $completed = 0; $remaining = 0; $percentage = 0

if ($hasTasks) {
    $taskLines = Get-Content $tasksFile -ErrorAction SilentlyContinue
    foreach ($line in $taskLines) {
        if ($line -match '^\s*- \[[ xX]\]') {
            $total++
            if ($line -match '^\s*- \[[xX]\]') {
                $completed++
            }
        }
    }
    $remaining = $total - $completed
    if ($total -gt 0) {
        $percentage = [math]::Floor($completed * 100 / $total)
    }
}

# Build AVAILABLE_DOCS list
$docs = @()
if (Test-Path (Join-Path $featureDir "research.md")) { $docs += "research.md" }
if (Test-Path (Join-Path $featureDir "data-model.md")) { $docs += "data-model.md" }
$contractsDir = Join-Path $featureDir "contracts"
if ((Test-Path $contractsDir) -and (Get-ChildItem -Path $contractsDir -ErrorAction SilentlyContinue | Select-Object -First 1)) {
    $docs += "contracts/"
}
if (Test-Path (Join-Path $featureDir "quickstart.md")) { $docs += "quickstart.md" }
if ($hasTasks) { $docs += "tasks.md" }

# Read persona (primary: feature_persona; fallback: driver for legacy)
$persona = ""
$personaFile = Join-Path $featureDir "persona.yaml"
if (Test-Path $personaFile) {
    $persona = Get-YamlValue -File $personaFile -Key "feature_persona"
    if (-not $persona) {
        $persona = Get-YamlValue -File $personaFile -Key "driver"
    }
}
if (-not $persona) {
    # Persona precedence: repo-level first, workspace fallback
    $persona = Read-DefaultPersonaValue -Root $gbmRoot
    if (-not $persona -and $workspaceRoot) {
        $persona = Read-DefaultPersonaValue -Root $workspaceRoot
    }
}

# Constitution path
$constitutionPath = Get-ConstitutionPath

# Architecture directories
try {
    $archDirs = @(Get-ArchitectureDirs)
} catch {
    $archDirs = @()
}

# Epic/slice detection
$epicContext = ""
if ($branch -match '--') {
    $epicPart = $branch -replace '--.*', ''
    $slicePart = $branch -replace '.*--', ''
    $registry = ""
    $regPath1 = Join-Path $workspaceRoot ".gobuildme/specs/epics/$epicPart/slice-registry.yaml"
    $regPath2 = Join-Path $gbmRoot ".gobuildme/specs/epics/$epicPart/slice-registry.yaml"
    if ($workspaceRoot -and (Test-Path $regPath1)) {
        $registry = $regPath1
    } elseif (Test-Path $regPath2) {
        $registry = $regPath2
    }
    if ($registry) {
        $epicContext = "epic:$epicPart,slice:$slicePart,registry:$registry"
    } else {
        $epicContext = "epic:$epicPart,slice:$slicePart"
        $expectedRegRoot = if ($workspaceRoot) { $workspaceRoot } else { $gbmRoot }
        $expectedReg = Join-Path $expectedRegRoot ".gobuildme/specs/epics/$epicPart/slice-registry.yaml"
        $warning = "Orphan slice: no slice-registry.yaml found. Expected at $expectedReg. Run /gbm.request from epic root to create the registry."
    }
}

# Skills manifest path and freshness check
$ManifestPath = Join-Path $gbmRoot ".gobuildme\skills-registry.json"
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

# Spec semantics config
# Spec semantics is always enabled — ignore manifest enabled value
$specSemanticsEnabled = $true
$specSemanticsDeltaDirName = "delta-specs"
$specSemanticsCanonicalDir = "specs/system"
$hasDeltaSpecs = $false

# Helper: validate a path-type spec_semantics value (rejects `..` traversal, no leading slash,
# alphanumeric/hyphens/underscores/dots/forward-slashes only). Returns default on failure.
function Resolve-SafeSsPath {
    param([string]$Value, [string]$Default)
    if (-not $Value -or
        $Value -match '\.\.(\/|\\|$)' -or
        $Value -match '^[/\\]' -or
        $Value -notmatch '^[a-zA-Z0-9._/-]+$') {
        return $Default
    }
    return $Value
}

$manifestJson = Join-Path $gbmRoot ".gobuildme/manifest.json"
if (Test-Path $manifestJson) {
    try {
        $manifestData = Get-Content $manifestJson -Raw | ConvertFrom-Json
        $ss = $manifestData.spec_semantics
        if ($ss) {
            # $specSemanticsEnabled is always true — skip reading enabled from manifest
            if ($ss.delta_dir_name -is [string] -and $ss.delta_dir_name) {
                $specSemanticsDeltaDirName = $ss.delta_dir_name
            }
            if ($ss.canonical_dir -is [string] -and $ss.canonical_dir) {
                $specSemanticsCanonicalDir = $ss.canonical_dir
            }
        }
    } catch {
        # Keep defaults
    }
}

# Validate path values: reject path traversal, leading slash, unsafe characters
$specSemanticsDeltaDirName = Resolve-SafeSsPath -Value $specSemanticsDeltaDirName -Default "delta-specs"
$specSemanticsCanonicalDir = Resolve-SafeSsPath -Value $specSemanticsCanonicalDir -Default "specs/system"

if ($specSemanticsEnabled) {
    $deltasDir = Join-Path $featureDir $specSemanticsDeltaDirName
    if (Test-Path $deltasDir -PathType Container) {
        $deltaFiles = Get-ChildItem -Path $deltasDir -Recurse -Filter "spec.md" -ErrorAction SilentlyContinue
        if ($deltaFiles -and @($deltaFiles).Count -gt 0) {
            $hasDeltaSpecs = $true
        }
    }
}

# Resolve workspace repos for context loading (Fix 20)
$workspaceReposList = @()
if ($mode -eq "workspace" -or $mode -eq "monorepo") {
    # For epic--slice branches: resolve from slice registry
    if ($branch -match '--' -and $epicContext -match 'registry:(.+)') {
        $regFile = $Matches[1]
        if (Test-Path $regFile) {
            $regContent = Get-Content $regFile -ErrorAction SilentlyContinue
            foreach ($line in $regContent) {
                if ($line -match 'relative_path:\s*(.+)') {
                    $workspaceReposList += $Matches[1].Trim()
                }
            }
        }
    }
    # Fallback: current repo only
    if ($workspaceReposList.Count -eq 0) {
        $currentRepoRel = ""
        if ($workspaceRoot -and $gbmRoot -ne $workspaceRoot) {
            try {
                $currentRepoRel = [System.IO.Path]::GetRelativePath($workspaceRoot, $gbmRoot)
            } catch {
                $currentRepoRel = Split-Path $gbmRoot -Leaf
            }
        }
        if ($currentRepoRel) {
            $workspaceReposList += $currentRepoRel
        }
    }
}

# Build result
$result = [ordered]@{
    feature_dir          = $featureDir
    branch               = $branch
    gbm_root             = $gbmRoot
    workspace_root       = $workspaceRoot
    mode                 = $mode
    workflow_mode        = $workflowMode
    artifacts            = [ordered]@{
        request             = $hasRequest
        spec                = $hasSpec
        plan                = $hasPlan
        tasks               = $hasTasks
        scope_json          = $hasScope
        verification_matrix = $hasVerification
    }
    task_progress        = [ordered]@{
        total      = $total
        completed  = $completed
        remaining  = $remaining
        percentage = $percentage
    }
    available_docs       = $docs
    constitution_path    = $constitutionPath
    architecture_dirs    = $archDirs
    persona              = $persona
    epic_context         = $epicContext
    spec_semantics       = [ordered]@{
        enabled        = $specSemanticsEnabled
        delta_dir_name = $specSemanticsDeltaDirName
        canonical_dir  = $specSemanticsCanonicalDir
        has_delta_specs = $hasDeltaSpecs
    }
    SKILLS_MANIFEST_PATH = $ManifestPath
    MANIFEST_FRESH       = $ManifestFresh
    workspace_repos      = $workspaceReposList
}
# Resolve context budget (dependency repos + trimming)
$ctxBudget = Resolve-ContextBudget -Repos @($workspaceReposList | Where-Object { $_ }) -WorkspaceRoot $workspaceRoot
$result["context_scope"] = [ordered]@{
    repos            = $ctxBudget.repos
    dependency_repos = $ctxBudget.dependency_repos
    total_repos      = $ctxBudget.total_repos
}
$result["truncated"] = $ctxBudget.truncated
$result["dropped_repos"] = $ctxBudget.dropped_repos

if ($warning) {
    $result["warning"] = $warning
}

$result | ConvertTo-Json -Compress -Depth 5
