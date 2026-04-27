<#
.SYNOPSIS
    Compute progress status and recommend next command for /gbm.resume.

.DESCRIPTION
    Checks artifact existence, counts task completion (phase-aware),
    determines next command via waterfall, outputs JSON.

.EXAMPLE
    .\resume-status.ps1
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

# Helper: convert feature dir path to branch-form name
# Standalone: /path/specs/my-feature/ → my-feature
# Sliced:     /path/specs/epics/my-epic/my-slice/ → my-epic--my-slice
function Get-BranchFormName($dir) {
    $leaf = Split-Path $dir -Leaf
    $parent = Split-Path (Split-Path $dir -Parent) -Leaf
    $grandparent = Split-Path (Split-Path (Split-Path $dir -Parent) -Parent) -Leaf
    if ($grandparent -eq "epics") {
        return "$parent--$leaf"
    }
    return $leaf
}

function Get-ProgressStorageMode {
    param([string]$GbmRoot)
    $configPath = Join-Path $GbmRoot ".gobuildme/config.yaml"
    $configValue = Read-ConfigYamlSectionValue -ConfigPath $configPath -Section "harness" -Key "progress_storage"
    if ($configValue -in @("ref", "delivery_branch")) {
        return $configValue
    }
    $manifestPath = Join-Path $GbmRoot ".gobuildme/manifest.json"
    if (-not (Test-Path $manifestPath -PathType Leaf)) {
        return "ref"
    }
    try {
        $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
        $value = "$($manifest.harness.progress_storage)".ToLower().Trim()
        if ($value -in @("ref", "delivery_branch")) {
            return $value
        }
    } catch {}
    return "ref"
}

function Get-CheckpointValueFromContent {
    param(
        [string]$Content,
        [string]$Key
    )
    if (-not $Content -or -not $Key) { return "" }
    $pattern = "^(?<k>$([regex]::Escape($Key))):\s*(?<v>.*)$"
    foreach ($line in ($Content -split "`n")) {
        $trimmed = $line.TrimEnd("`r")
        if ($trimmed -match $pattern) {
            return $Matches["v"]
        }
    }
    return ""
}

# Check for protected branch
$warning = ""
$availFeatures = @()
$isProtected = $false
$protectedBranches = @("main", "master", "develop", "dev", "staging", "production", "prod")
if ($protectedBranches -contains $branch) {
    $isProtected = $true
    $warning = "On protected branch '$branch'. Switch to a feature branch to resume work."
    $availRoot = if ($gbmRoot) { $gbmRoot } else { $workspaceRoot }
    try {
        $availFeatures = @(Get-AllFeatureDirs -RepoRoot $availRoot | ForEach-Object { Get-BranchFormName $_ })
    } catch {
        $availFeatures = @()
    }
}

# Resolve feature directory
$featureDir = Get-FeatureDir -FeatureName $branch

# Check if feature directory exists
if (-not (Test-Path $featureDir -PathType Container)) {
    $availRoot = if ($gbmRoot) { $gbmRoot } else { $workspaceRoot }
    try {
        $availFeatures = @(Get-AllFeatureDirs -RepoRoot $availRoot | ForEach-Object { Get-BranchFormName $_ })
    } catch {
        $availFeatures = @()
    }
    $result = [ordered]@{
        error = "No feature directory found for branch $branch. Run /gbm.request to start a new feature."
        branch = $branch
        gbm_root = $gbmRoot
        workspace_root = $workspaceRoot
        available_features = $availFeatures
    }
    $result | ConvertTo-Json -Compress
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

$featureSlug = Get-BranchFormName $featureDir
$gitRoot = $null
try {
    $gitRoot = Get-GitRoot
} catch {
    $gitRoot = $null
}
$progressStorage = Get-ProgressStorageMode -GbmRoot $gbmRoot
$checkpointAvailable = $false
$checkpointSource = "none"
$checkpointTimestamp = ""
$checkpointCommand = ""
$checkpointNextCommand = ""
$checkpointPersona = ""

if ($progressStorage -eq "ref" -and $gitRoot -and $featureSlug) {
    $checkpointRef = "refs/gbm/progress/$featureSlug"
    $hasRef = git -C $gitRoot rev-parse --verify "$checkpointRef`^{commit}" 2>$null
    if ($LASTEXITCODE -eq 0) {
        $checkpointContent = git -C $gitRoot show "$checkpointRef`:checkpoint.yaml" 2>$null
        if ($LASTEXITCODE -eq 0 -and $checkpointContent) {
            $checkpointAvailable = $true
            $checkpointSource = "progress_ref"
            $checkpointTimestamp = Get-CheckpointValueFromContent -Content $checkpointContent -Key "timestamp"
            $checkpointCommand = Get-CheckpointValueFromContent -Content $checkpointContent -Key "command"
            $checkpointNextCommand = Get-CheckpointValueFromContent -Content $checkpointContent -Key "next_command"
            $checkpointPersona = Get-CheckpointValueFromContent -Content $checkpointContent -Key "persona"
        }
    }
}

if (-not $checkpointAvailable) {
    $checkpointFile = Join-Path $featureDir "verification/checkpoint.yaml"
    if (Test-Path $checkpointFile -PathType Leaf) {
        $checkpointContent = Get-Content $checkpointFile -Raw -ErrorAction SilentlyContinue
        if ($checkpointContent) {
            $checkpointAvailable = $true
            $checkpointSource = "filesystem"
            $checkpointTimestamp = Get-CheckpointValueFromContent -Content $checkpointContent -Key "timestamp"
            $checkpointCommand = Get-CheckpointValueFromContent -Content $checkpointContent -Key "command"
            $checkpointNextCommand = Get-CheckpointValueFromContent -Content $checkpointContent -Key "next_command"
            $checkpointPersona = Get-CheckpointValueFromContent -Content $checkpointContent -Key "persona"
        }
    }
}

$resumeStatePath = Join-Path $featureDir "verification/resume-state.json"
$resumeStateLoaded = $false
$resumeStateCurrentStage = ""
$resumeStateLastCompletedStep = ""
$resumeStatePhaseOutcome = ""
$resumeStateBlockers = @()
$resumeStateWarnings = @()
$continuationPhase = ""
$continuationReason = ""
$continuationNextCommand = ""
$continuationItems = @()
if (Test-Path $resumeStatePath -PathType Leaf) {
    try {
        $resumeState = Get-Content $resumeStatePath -Raw -ErrorAction Stop | ConvertFrom-Json
        $resumeStateLoaded = $true
        if ($resumeState.continuation.incomplete_phase) {
            $continuationPhase = "$($resumeState.continuation.incomplete_phase)"
        }
        if ($resumeState.continuation.incomplete_reason) {
            $continuationReason = "$($resumeState.continuation.incomplete_reason)"
        }
        if ($resumeState.continuation.mandatory_next_command) {
            $continuationNextCommand = "$($resumeState.continuation.mandatory_next_command)"
        } elseif ($resumeState.recommended_next_command) {
            $continuationNextCommand = "$($resumeState.recommended_next_command)"
        }
        if ($resumeState.continuation.remaining_required_items) {
            foreach ($item in @($resumeState.continuation.remaining_required_items)) {
                if ("$item".Trim()) { $continuationItems += "$item".Trim() }
            }
        }
        if ($resumeState.current_stage) {
            $resumeStateCurrentStage = "$($resumeState.current_stage)"
        }
        if ($resumeState.last_completed_command) {
            $resumeStateLastCompletedStep = "$($resumeState.last_completed_command)"
        }
        if ($resumeState.phase_outcome) {
            $resumeStatePhaseOutcome = "$($resumeState.phase_outcome)"
        }
        if ($resumeState.blockers) {
            foreach ($item in @($resumeState.blockers)) {
                if ("$item".Trim()) { $resumeStateBlockers += "$item".Trim() }
            }
        }
        if ($resumeState.gate_summary -and $resumeState.gate_summary.warnings) {
            foreach ($item in @($resumeState.gate_summary.warnings)) {
                if ("$item".Trim()) { $resumeStateWarnings += "$item".Trim() }
            }
        }
    } catch {
        $resumeStateLoaded = $false
    }
}

if ($resumeStateCurrentStage -eq "tests") {
    $resumeStateCurrentStage = "verify"
}

# Artifact existence
$tasksFile = Join-Path $featureDir "tasks.md"
$progressFile = Join-Path $featureDir "verification/gbm-progress.txt"
$verificationMatrix = Join-Path $featureDir "verification/verification-matrix.json"

$hasRequest = Test-Path (Join-Path $featureDir "request.md")
$hasSpec = Test-Path (Join-Path $featureDir "spec.md")
$hasPlan = Test-Path (Join-Path $featureDir "plan.md")
$hasTasks = Test-Path $tasksFile
$hasQuickfixLog = Test-Path (Join-Path $featureDir "quickfix-log.md")
$hasProgress = Test-Path $progressFile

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

# Phase-aware counting
function Count-Total($pattern) {
    if (-not $hasTasks) { return 0 }
    $count = 0
    foreach ($line in $taskLines) {
        if ($line -match "^\s*- \[[ xX]\]\s+$pattern") { $count++ }
    }
    return $count
}

function Count-Done($pattern) {
    if (-not $hasTasks) { return 0 }
    $count = 0
    foreach ($line in $taskLines) {
        if ($line -match "^\s*- \[[xX]\]\s+$pattern") { $count++ }
    }
    return $count
}

function Get-Remaining($t, $d) {
    if ($t -gt $d) { return ($t - $d) } else { return 0 }
}

# Phase patterns
$phases = @{
    "1"  = "A\d+([.:)\-]|\s|$)"
    "2"  = "[1-3]([.:)\-]|\s|$)"
    "3"  = "[4-5]([.:)\-]|\s|$)"
    "4"  = "[6-9]([.:)\-]|\s|$)"
    "5"  = "1[0-2]([.:)\-]|\s|$)"
    "6"  = "(1[3-4]|T0?2[2-4])([.:)\-]|\s|$)"
    "7"  = "R[1-5]([.:)\-]|\s|$)"
    "8"  = "T[1-3]([.:)\-]|\s|$)"
    "9"  = "RV[1-4]([.:)\-]|\s|$)"
    "10" = "P[1-3]([.:)\-]|\s|$)"
}

$phaseStatus = [ordered]@{}
$pRemaining = @{}
foreach ($p in 1..10) {
    if ($workflowMode -eq "full") {
        $pat = $phases["$p"]
        $pt = Count-Total $pat
        $pd = Count-Done $pat
        $pr = Get-Remaining $pt $pd
    } else {
        $pt = 0; $pd = 0; $pr = 0
    }
    $pRemaining["$p"] = $pr
    $phaseStatus["phase_$p"] = [ordered]@{ total = $pt; done = $pd; remaining = $pr }
}

# IMPL_REM = sum of Phases 2-7 remaining
$implRem = $pRemaining["2"] + $pRemaining["3"] + $pRemaining["4"] + $pRemaining["5"] + $pRemaining["6"] + $pRemaining["7"]

# Waterfall for next command (mode-aware)
$nextCmd = ""
$liteState = ""
switch ($workflowMode) {
    "lite" {
        if (-not (Test-Path (Join-Path $featureDir "request.md"))) {
            $nextCmd = "/gbm.lite.request"
        } elseif (-not (Test-Path (Join-Path $featureDir "plan.md")) -or -not (Test-Path $tasksFile) -or $total -eq 0) {
            $nextCmd = "/gbm.lite.plan"
        } elseif ($remaining -gt 0) {
            $nextCmd = "/gbm.lite.implement"
        } else {
            # All tasks done — determine pushed state
            if ($checkpointCommand -eq "gbm.lite.push") {
                $nextCmd = ""  # feature_pushed will be set true below
            } elseif ($checkpointAvailable) {
                $nextCmd = "/gbm.lite.push"
            } else {
                $liteState = "ambiguous_pushed"
                $nextCmd = ""
            }
        }
    }
    "quickfix" {
        if (-not (Test-Path (Join-Path $featureDir "request.md"))) {
            $nextCmd = "/gbm.quickfix"
        } elseif (Test-Path (Join-Path $featureDir "quickfix-log.md")) {
            $nextCmd = ""
        } else {
            $nextCmd = "/gbm.quickfix"
        }
    }
    default {
        if (-not (Test-Path (Join-Path $featureDir "request.md"))) {
            $nextCmd = "/gbm.request"
        } elseif (-not (Test-Path (Join-Path $featureDir "spec.md"))) {
            $nextCmd = "/gbm.specify"
        } elseif ((Test-Path (Join-Path $featureDir "spec.md")) -and (Select-String -Path (Join-Path $featureDir "spec.md") -Pattern 'artifact_type' -Quiet) -and -not (Select-String -Path (Join-Path $featureDir "spec.md") -Pattern 'artifact_type.*specify' -Quiet)) {
            # spec.md has artifact_type but NOT specify — still minimal (handles bare, quoted, single-quoted)
            $nextCmd = "/gbm.specify"
        } elseif (-not (Test-Path (Join-Path $featureDir "plan.md"))) {
            $nextCmd = "/gbm.plan"
        } elseif (-not (Test-Path $tasksFile)) {
            $nextCmd = "/gbm.tasks"
        } elseif ($total -eq 0) {
            $nextCmd = "/gbm.tasks"
        } elseif ($pRemaining["1"] -gt 0) {
            $nextCmd = "/gbm.analyze"
        } elseif ($implRem -gt 0) {
            $nextCmd = "/gbm.implement"
        } elseif ($pRemaining["8"] -gt 0) {
            $nextCmd = "/gbm.verify"
        } elseif ($pRemaining["9"] -gt 0) {
            $nextCmd = "/gbm.review"
        } elseif ($pRemaining["10"] -gt 0) {
            $nextCmd = "/gbm.push"
        } elseif ($phaseStatus["phase_10"].total -eq 0) {
            $nextCmd = "/gbm.push"
        }
    }
}

# Prefer explicit checkpoint recommendation when available AND mode-compatible.
if ($checkpointNextCommand -and $checkpointNextCommand -match '^/gbm(\.[A-Za-z0-9_.-]+)+$') {
    $checkpointModeOk = $false
    switch ($workflowMode) {
        "lite" {
            if ($checkpointNextCommand -like "/gbm.lite.*") { $checkpointModeOk = $true }
        }
        "quickfix" {
            if ($checkpointNextCommand -like "/gbm.quickfix*") { $checkpointModeOk = $true }
        }
        default {
            # Full-mode: accept anything except lite/quickfix commands
            if ($checkpointNextCommand -notlike "/gbm.lite.*" -and $checkpointNextCommand -notlike "/gbm.quickfix*") {
                $checkpointModeOk = $true
            }
        }
    }
    if ($checkpointModeOk) {
        $nextCmd = $checkpointNextCommand
    }
}

if ($resumeStateLoaded) {
    $nextCmd = $continuationNextCommand
}

# Derive last_completed_step (reverse waterfall, mode-aware)
$lastCompletedStep = ""
switch ($workflowMode) {
    "lite" {
        if ($liteState -eq "ambiguous_pushed") {
            $lastCompletedStep = ""  # suppress in ambiguous state
        } elseif ($checkpointCommand -eq "gbm.lite.push") {
            $lastCompletedStep = "/gbm.lite.push"
        } elseif ($remaining -eq 0 -and $total -gt 0) {
            $lastCompletedStep = "/gbm.lite.implement"
        } elseif ($hasTasks -and (Test-Path (Join-Path $featureDir "plan.md"))) {
            $lastCompletedStep = "/gbm.lite.plan"
        } elseif (Test-Path (Join-Path $featureDir "request.md")) {
            $lastCompletedStep = "/gbm.lite.request"
        }
    }
    "quickfix" {
        if (Test-Path (Join-Path $featureDir "quickfix-log.md")) {
            $lastCompletedStep = "/gbm.quickfix"
        } elseif (Test-Path (Join-Path $featureDir "request.md")) {
            $lastCompletedStep = "/gbm.quickfix"
        }
    }
    default {
        if ($phaseStatus["phase_10"].total -gt 0 -and $pRemaining["10"] -eq 0) {
            $lastCompletedStep = "/gbm.push"
        } elseif ($phaseStatus["phase_9"].total -gt 0 -and $pRemaining["9"] -eq 0) {
            $lastCompletedStep = "/gbm.review"
        } elseif ($phaseStatus["phase_8"].total -gt 0 -and $pRemaining["8"] -eq 0) {
            $lastCompletedStep = "/gbm.verify"
        } elseif ($implRem -eq 0 -and $pRemaining["1"] -eq 0 -and $total -gt 0) {
            $lastCompletedStep = "/gbm.implement"
        } elseif ($phaseStatus["phase_1"].total -gt 0 -and $pRemaining["1"] -eq 0) {
            $lastCompletedStep = "/gbm.analyze"
        } elseif ($hasTasks -and $total -gt 0) {
            $lastCompletedStep = "/gbm.tasks"
        } elseif (Test-Path (Join-Path $featureDir "plan.md")) {
            $lastCompletedStep = "/gbm.plan"
        } elseif (Test-Path (Join-Path $featureDir "spec.md")) {
            # Distinguish: enriched (specify), minimal (spec), or legacy (no artifact_type)
            if (Select-String -Path (Join-Path $featureDir "spec.md") -Pattern 'artifact_type.*specify' -Quiet) {
                $lastCompletedStep = "/gbm.specify"
            } elseif (Select-String -Path (Join-Path $featureDir "spec.md") -Pattern 'artifact_type' -Quiet) {
                # Has artifact_type but not specify — minimal prospective spec
                $lastCompletedStep = "/gbm.request"
            } else {
                # No artifact_type — legacy spec, treat as specify done (backward compat)
                $lastCompletedStep = "/gbm.specify"
            }
        } elseif (Test-Path (Join-Path $featureDir "request.md")) {
            $lastCompletedStep = "/gbm.request"
        }
    }
}

if ($resumeStateLoaded -and $resumeStateLastCompletedStep) {
    $lastCompletedStep = $resumeStateLastCompletedStep
}

# feature_pushed check (mode-aware)
$featurePushed = $false
switch ($workflowMode) {
    "lite" {
        if ($checkpointCommand -eq "gbm.lite.push") {
            $featurePushed = $true
        }
    }
    "quickfix" {
        if (Test-Path (Join-Path $featureDir "quickfix-log.md")) {
            $featurePushed = $true
        }
    }
    default {
        $featurePushed = ($phaseStatus["phase_10"].total -gt 0) -and ($pRemaining["10"] -eq 0)
    }
}

if ($resumeStateLoaded -and $resumeStateLastCompletedStep -and -not $continuationNextCommand) {
    if ($resumeStateLastCompletedStep -in @("/gbm.push", "/gbm.lite.push", "/gbm.quickfix")) {
        $featurePushed = $true
    }
}

# Next incomplete tasks (up to 5)
$nextTasks = @()
if ($hasTasks) {
    foreach ($line in $taskLines) {
        if ($line -match '^\s*-\s*\[\s\]' -and $nextTasks.Count -lt 5) {
            $nextTasks += $line.Trim()
        }
    }
}

# Extract last session summary from progress file
$lastSessionSummary = @()
if ($hasProgress) {
    $progressLines = Get-Content $progressFile -ErrorAction SilentlyContinue
    $lastSessionIdx = -1
    for ($i = 0; $i -lt $progressLines.Count; $i++) {
        if ($progressLines[$i] -match '^### Session') {
            $lastSessionIdx = $i
        }
    }
    if ($lastSessionIdx -ge 0) {
        $inIssues = $false; $inNext = $false
        for ($i = $lastSessionIdx; $i -lt $progressLines.Count; $i++) {
            $line = $progressLines[$i]
            if ($i -gt $lastSessionIdx -and $line -match '^### Session') { break }
            if ($line -match '^\s*\*\*Status\*\*:') { $lastSessionSummary += $line.Trim() }
            if ($line -match '^\s*\*\*Phase\*\*:') { $lastSessionSummary += $line.Trim() }
            if ($line -match '^\s*\*\*Issues Encountered\*\*:') { $lastSessionSummary += $line.Trim(); $inIssues = $true; $inNext = $false; continue }
            if ($line -match '^\s*\*\*Next Steps') { $lastSessionSummary += $line.Trim(); $inNext = $true; $inIssues = $false; continue }
            if ($inIssues -and $line -match '^\s*-') { $lastSessionSummary += $line.Trim(); continue }
            if ($inNext -and $line -match '^\s*\d+\.') { $lastSessionSummary += $line.Trim(); continue }
            if ($line -match '^\s*\*\*') { $inIssues = $false; $inNext = $false }
        }
    }
}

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
if (-not $persona -and $checkpointPersona) {
    $persona = $checkpointPersona
}

# Read participants
$participants = ""
if (Test-Path $personaFile) {
    $participants = Get-YamlValue -File $personaFile -Key "participants"
}

# Check git status
$hasUncommitted = $false
try {
    $gitStatus = git status --porcelain 2>$null
    if ($gitStatus) { $hasUncommitted = $true }
} catch {}

# Verification matrix
$verification = @{}
if (Test-Path $verificationMatrix) {
    try {
        $matrixContent = Get-Content $verificationMatrix -Raw | ConvertFrom-Json
        $proofItems = @($matrixContent.proof_items)
        if (-not $proofItems -or $proofItems.Count -eq 0) {
            $allItems = @($matrixContent.verification_items)
            $proofItems = @($allItems | Where-Object { $_ -is [pscustomobject] -and $_.type -ne 'policy_compliance' })
        }
        $vTotal = $proofItems.Count
        $vPassing = @($proofItems | Where-Object { $_.passes -eq $true }).Count
        # missing_evidence mirrors validate_evidence_coverage(): proof items only
        $vMissingEvidence = @($proofItems | Where-Object { $_.passes -eq $true -and (-not $_.verification_evidence -or ([string]$_.verification_evidence).Trim() -eq '') }).Count
        $verification = [ordered]@{ total = $vTotal; passing = $vPassing; failing = ($vTotal - $vPassing); missing_evidence = $vMissingEvidence }
    } catch {
        $verification = @{}
    }
}

# Evidence warning (full mode only): warn when next command is review/push but evidence gaps exist
$evidenceWarning = ""
if ($workflowMode -eq "full") {
    $missingEv = if ($verification.missing_evidence) { $verification.missing_evidence } else { 0 }
    if ($nextCmd -in @("/gbm.review", "/gbm.push") -and $missingEv -gt 0) {
        $evidenceWarning = "$missingEv passed verification item(s) missing verification_evidence — may warn or block at review/push (depends on evidence_gate setting)"
    }
}

# Architecture freshness — cheap projection using existing freshness script
$archFreshness = "unknown"
$archScript = Join-Path (Get-Location) ".gobuildme/scripts/powershell/check-architecture-freshness.ps1"
if (Test-Path $archScript) {
    try {
        $archOutput = & $archScript 2>&1
        if ($LASTEXITCODE -eq 0) {
            if ("$archOutput" -match "^UNKNOWN:") { $archFreshness = "unknown" }
            else { $archFreshness = "current" }
        } else { $archFreshness = "stale" }
    } catch { $archFreshness = "unknown" }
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
        if (-not $warning) {
            $warning = "Orphan slice: no slice-registry.yaml found. Expected at $expectedReg. Run /gbm.request from epic root to create the registry."
        }
    }
}

# Workspace repos resolution (Fix 20: context management)
$workspaceReposList = @()
if ($mode -eq "workspace" -or $mode -eq "monorepo") {
    # For epic--slice branches: resolve from slice registry
    if ($epicContext -match 'registry:(.+)') {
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
    feature_dir = $featureDir
    branch = $branch
    gbm_root = $gbmRoot
    workspace_root = $workspaceRoot
    mode = $mode
    workflow_mode = $workflowMode
    artifacts = [ordered]@{
        request = $hasRequest
        spec = $hasSpec
        plan = $hasPlan
        tasks = $hasTasks
        quickfix_log = $hasQuickfixLog
    }
    task_progress = [ordered]@{
        total = $total
        completed = $completed
        remaining = $remaining
        percentage = $percentage
    }
    phase_status = $phaseStatus
    verification = $verification
    current_stage = $resumeStateCurrentStage
    phase_outcome = $resumeStatePhaseOutcome
    blockers = $resumeStateBlockers
    warnings = $resumeStateWarnings
    next_command = $nextCmd
    next_tasks = $nextTasks
    last_session_summary = $lastSessionSummary
    last_completed_step = $lastCompletedStep
    lite_state = $liteState
    feature_pushed = $featurePushed
    has_progress_notes = $hasProgress
    has_uncommitted_changes = $hasUncommitted
    checkpoint_available = $checkpointAvailable
    checkpoint_source = $checkpointSource
    checkpoint_timestamp = $checkpointTimestamp
    checkpoint_command = $checkpointCommand
    checkpoint_next_command = $checkpointNextCommand
    continuation = [ordered]@{
        incomplete_phase = $continuationPhase
        incomplete_reason = $continuationReason
        mandatory_next_command = $continuationNextCommand
        remaining_required_items = $continuationItems
    }
    persona = $persona
    participants = $participants
    epic_context = $epicContext
    workspace_repos = $workspaceReposList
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

# Readiness vocabulary — normalized projections
$missingEvidenceCount = if ($verification.missing_evidence) { $verification.missing_evidence } else { 0 }
$result["readiness"] = [ordered]@{
    dirty_tree              = $hasUncommitted
    branch_safety           = if ($isProtected) { "protected" } else { "safe" }
    architecture_freshness  = $archFreshness
    task_completion         = "$completed/$total"
    missing_evidence        = $missingEvidenceCount
}

if ($warning) {
    $result["warning"] = $warning
}
if ($isProtected) {
    $result["available_features"] = $availFeatures
}
if ($evidenceWarning) {
    $result["evidence_warning"] = $evidenceWarning
}

$result | ConvertTo-Json -Compress -Depth 5
