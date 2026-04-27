#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Validates slice scope consistency and constitution traceability.

.DESCRIPTION
    Ensures PRs only touch files within declared scope. Validates three layers:
    - Scope validation: Changed files match scope.json allowed_files/patterns
    - Constitution traceability: spec.md/plan.md have Constitution Alignment section
    - Cross-slice overlap: No scope conflicts with other slices in same epic

.PARAMETER Feature
    Feature name or branch name to validate.

.PARAMETER Strict
    Deprecated. Ignored. Slice validation is advisory only.

.PARAMETER Json
    Output results in JSON format.

.PARAMETER Quiet
    Suppress informational output.

.EXAMPLE
    ./validate-slice-consistency.ps1 -Feature "user-auth--backend-api"

.EXAMPLE
    ./validate-slice-consistency.ps1 -Feature "user-auth--backend-api" -Json
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [string]$Feature,

    [switch]$Strict,

    [switch]$Json,

    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'

# JSON mode implies quiet (logs go to report file)
if ($Json) {
    $Quiet = $true
}

# Source common functions
. "$PSScriptRoot/common.ps1"

# Initialize result variables
$script:ScopeStatus = "skip"
$script:ScopePrecision = "unknown"
$script:FilesChecked = 0
$script:Violations = @()

$script:ConstitutionStatus = "skip"
$script:PrinciplesTotal = 0
$script:PrinciplesAddressed = 0
$script:Unreferenced = @()

$script:OverlapStatus = "skip"
$script:Overlaps = @()

$script:OverallStatus = "pass"
$script:EnforcementMode = "warn"

# Resolve paths
$GobuildmeRoot = Get-GoBuildMeRoot
$WorkspaceRoot = Get-WorkspaceRoot

# Determine feature directory
if ($Feature) {
    $FeatureDir = Get-FeatureDir -FeatureName $Feature
} else {
    $currentBranch = Get-CurrentBranch
    if ($currentBranch) {
        $FeatureDir = Get-FeatureDir -FeatureName $currentBranch
        $Feature = $currentBranch
    }
}

if (-not $FeatureDir) {
    Write-Error "ERROR: Cannot resolve feature directory"
    exit 1
}

$ScopeFile = Join-Path $FeatureDir "scope.json"

# Slice scope validation is advisory only — strict mode is not supported
if ($Strict) {
    Write-Warning "-Strict flag is deprecated and ignored. Slice validation is advisory only."
}

function Test-ManagedArtifactPath {
    param([string]$File)

    $patterns = @(
        '^\.gitignore$',
        '^\.env\.example$',
        '^(CLAUDE|AGENTS|GEMINI)\.md$',
        '^(package-lock\.json|pnpm-lock\.yaml|yarn\.lock)$',
        '^next\.config\..+$',
        '(^|.*/)next-env\.d\.ts$',
        '^scripts/',
        '.*\.tsbuildinfo$',
        '(^|.*/)\.next/',
        '^\.gobuildme/config/setup\.done$',
        '^\.gobuildme/config\.yaml$',
        '^\.gobuildme/config/',
        '^\.gobuildme/manifest\.json$',
        '^\.gobuildme/metadata/',
        '^\.gobuildme/validation/',
        '^\.gobuildme/review/',
        '^\.gobuildme/test-results/',
        '^\.gobuildme/docs/technical/architecture/',
        '^\.gobuildme/specs/[^/]+/request\.md$',
        '^\.gobuildme/specs/[^/]+/spec\.md$',
        '^\.gobuildme/specs/[^/]+/plan\.md$',
        '^\.gobuildme/specs/[^/]+/tasks\.md$',
        '^\.gobuildme/specs/[^/]+/research\.md$',
        '^\.gobuildme/specs/[^/]+/decisions\.md$',
        '^\.gobuildme/specs/[^/]+/persona\.ya?ml$',
        '^\.gobuildme/specs/[^/]+/target-map\.json$',
        '^\.gobuildme/specs/[^/]+/effective-context\.json$',
        '^\.gobuildme/specs/[^/]+/data-model\.md$',
        '^\.gobuildme/specs/[^/]+/quickstart\.md$',
        '^\.gobuildme/specs/[^/]+/contracts/',
        '^\.gobuildme/specs/[^/]+/delta-specs/[^/]+/spec\.md$',
        '^\.gobuildme/specs/[^/]+/validation/',
        '^\.gobuildme/specs/[^/]+/verification/',
        '^\.gobuildme/specs/[^/]+/docs/technical/architecture/',
        '^\.gobuildme/specs/.+/scope\.json$',
        '(^|.*/)scope\.json\.tmp\.[^.]+$',
        '^verification/(resume-state\.json|checkpoint\.yaml|end-state-verification\.json)$',
        '(^|.*/)__pycache__/',
        '.*\.pyc$',
        '^uv\.lock$'
    )

    foreach ($pattern in $patterns) {
        if ($File -match $pattern) {
            return $true
        }
    }
    return $false
}

function Sync-ScopeFromRegistry {
    $branch = Get-CurrentBranch
    $epicInfo = Get-EpicFromBranch -Branch $branch

    if (-not $epicInfo) {
        # Check if scope.json has epic_slug (existing slice)
        $existingEpic = Get-JsonValue -File $ScopeFile -Key "epic_slug"
        if (-not $existingEpic) {
            return  # Not an epic slice
        }
        $epicSlug = $existingEpic
        $sliceName = Get-JsonValue -File $ScopeFile -Key "slice_name"
    } else {
        $epicSlug = $epicInfo.EpicSlug
        $sliceName = $epicInfo.SliceName
    }

    $registryPath = Join-Path $WorkspaceRoot ".gobuildme/specs/epics/$epicSlug/slice-registry.yaml"

    if (-not (Test-Path $registryPath)) {
        if (-not $Quiet) { Write-Host "WARN: Registry not found at $registryPath" }
        return
    }

    if (-not $Quiet) { Write-Host "INFO: Syncing metadata from registry (epic: $epicSlug, slice: $sliceName)" }

    # Extract registry mode
    $registryMode = Get-YamlValue -File $registryPath -Key "mode"

    # Update scope.json with metadata (doesn't overwrite allowed_files/patterns)
    if (Test-Path $ScopeFile) {
        $scope = Get-Content $ScopeFile -Raw | ConvertFrom-Json
    } else {
        $scope = @{ scope_precision = "coarse" }
    }

    $scope | Add-Member -NotePropertyName "epic_slug" -NotePropertyValue $epicSlug -Force
    $scope | Add-Member -NotePropertyName "slice_name" -NotePropertyValue $sliceName -Force
    $scope | Add-Member -NotePropertyName "registry_mode" -NotePropertyValue $registryMode -Force

    if (-not $scope.scope_source -or $scope.scope_source -notin @("plan", "manual")) {
        $scope | Add-Member -NotePropertyName "scope_source" -NotePropertyValue "slice-registry" -Force
    }

    $scope | ConvertTo-Json -Depth 10 | Set-Content $ScopeFile
}

function Test-SliceScope {
    # 1. Sync scope from registry (if epic) - only syncs metadata
    Sync-ScopeFromRegistry

    # 2. Load scope.json
    if (-not (Test-Path $ScopeFile)) {
        if (-not $Quiet) { Write-Host "WARN: No scope.json found at $ScopeFile" }
        $script:ScopeStatus = "skip"
        $script:ScopePrecision = "unknown"
        return
    }

    # 3. Check scope_precision
    $scopePrecision = Get-JsonValue -File $ScopeFile -Key "scope_precision"
    $script:ScopePrecision = if ($scopePrecision) { $scopePrecision } else { "unknown" }

    if ($scopePrecision -eq "coarse" -or -not $scopePrecision) {
        if (-not $Quiet) {
            Write-Host "INFO: Scope is coarse (not yet refined). Run /gbm.plan to refine."
            Write-Host "SKIP: File-level scope validation skipped for coarse scope."
        }
        $script:ScopeStatus = "skip"
        return
    }

    # 4. Get registry mode for path normalization
    $registryMode = Get-JsonValue -File $ScopeFile -Key "registry_mode"
    $modulePath = Get-JsonValue -File $ScopeFile -Key "module_path"
    $repoPath = Get-JsonValue -File $ScopeFile -Key "repo_path"

    # 5. Get files changed in current branch vs base branch
    $baseBranch = Get-BaseBranch
    $mergeBase = git merge-base "origin/$baseBranch" HEAD 2>$null

    if ($mergeBase) {
        $changedFiles = git diff --name-only "$mergeBase...HEAD" 2>$null
    } elseif (git rev-parse "origin/$baseBranch" 2>$null) {
        $changedFiles = git diff --name-only "origin/$baseBranch...HEAD" 2>$null
    } elseif (git rev-parse $baseBranch 2>$null) {
        $changedFiles = git diff --name-only "$baseBranch...HEAD" 2>$null
    } else {
        if (-not $Quiet) { Write-Host "WARN: No tracked base branch found, using local history fallback" }
        $emptyTree = git hash-object -t tree /dev/null 2>$null
        if ($emptyTree) {
            $changedFiles = git diff --name-only $emptyTree HEAD 2>$null
        }
        if (-not $changedFiles) {
            $changedFiles = git show --pretty='' --name-only HEAD 2>$null
        }
    }

    if (-not $changedFiles) {
        $script:ScopeStatus = "pass"
        $script:FilesChecked = 0
        return
    }

    $changedFilesList = $changedFiles -split "`n" | Where-Object { $_ }

    # 6. Filter to relevant files (for monorepo module filtering)
    $sliceBase = ""
    if ($registryMode -eq "cross_module" -and $modulePath) {
        $sliceBase = $modulePath
    }

    $relevantFiles = @()
    foreach ($file in $changedFilesList) {
        if (-not $sliceBase -or $file.StartsWith("$sliceBase/")) {
            $relevantFiles += $file
        }
    }

    # 7. Check each file against scope
    $violations = @()
    $checkedFiles = @()
    foreach ($file in $relevantFiles) {
        $normalizedFile = Get-NormalizedPathForScope -File $file -Mode $registryMode -ModulePath $modulePath -RepoPath $repoPath

        if (Test-FileInScope -File $normalizedFile -ScopeFile $ScopeFile) {
            $checkedFiles += $file
        } elseif (Test-ManagedArtifactPath -File $file) {
            continue
        } else {
            $checkedFiles += $file
            $violations += "$file (normalized: $normalizedFile)"
        }
    }

    $script:FilesChecked = $checkedFiles.Count
    $script:Violations = $violations

    if ($violations.Count -gt 0) {
        $script:ScopeStatus = "fail"
        if (-not $Quiet) {
            Write-Host "SCOPE VIOLATIONS: $($violations.Count) files outside declared scope"
            foreach ($v in $violations) {
                Write-Host "  - $v"
            }
        }
    } else {
        $script:ScopeStatus = "pass"
        if (-not $Quiet) {
            Write-Host "SCOPE CHECK: PASS - All $($checkedFiles.Count) relevant files within declared scope"
        }
    }
}

function Test-ConstitutionAlignment {
    $specFile = Join-Path $FeatureDir "spec.md"
    $planFile = Join-Path $FeatureDir "plan.md"

    if (-not $ConstitutionPath -or -not (Test-Path $ConstitutionPath)) {
        if (-not $Quiet) { Write-Host "WARN: No constitution found" }
        $script:ConstitutionStatus = "skip"
        return
    }

    # Extract principle IDs from constitution (HTML comments)
    $constitutionContent = Get-Content $ConstitutionPath -Raw
    $principles = [regex]::Matches($constitutionContent, '<!-- PRINCIPLE: ([^>]+) -->') | ForEach-Object { $_.Groups[1].Value.Trim() }

    if (-not $principles -or $principles.Count -eq 0) {
        if (-not $Quiet) { Write-Host "INFO: Constitution has no machine-readable principle tags" }
        $script:ConstitutionStatus = "skip"
        return
    }

    $script:PrinciplesTotal = $principles.Count

    # Check for explicit "Constitution Alignment" section in spec/plan
    $hasAlignmentSection = $false
    $addressedPrinciples = @()

    foreach ($file in @($specFile, $planFile)) {
        if (Test-Path $file) {
            $content = Get-Content $file -Raw
            if ($content -match '(?m)^## Constitution Alignment') {
                $hasAlignmentSection = $true
                # Extract principle IDs from bullet list (- **principle-id**: ...)
                $matches = [regex]::Matches($content, '(?m)^\s*-\s+\*\*([^*]+)\*\*:')
                foreach ($m in $matches) {
                    $addressedPrinciples += $m.Groups[1].Value.Trim()
                }
            }
        }
    }

    if (-not $hasAlignmentSection) {
        if (-not $Quiet) {
            Write-Host "WARN: No '## Constitution Alignment' section found in spec.md or plan.md"
            Write-Host "TIP: Add a section listing which principles this feature addresses"
        }
        $script:PrinciplesAddressed = 0
        $script:Unreferenced = $principles
        $script:ConstitutionStatus = "warn"
        return
    }

    # Find unaddressed principles (excluding N/A marked ones)
    $unreferenced = @()
    foreach ($principle in $principles) {
        $found = $false
        foreach ($ref in $addressedPrinciples) {
            if ($ref -eq $principle -or $ref -eq "N/A $principle") {
                $found = $true
                break
            }
        }
        if (-not $found) {
            $unreferenced += $principle
        }
    }

    $script:PrinciplesAddressed = $script:PrinciplesTotal - $unreferenced.Count
    $script:Unreferenced = $unreferenced

    if ($unreferenced.Count -gt 0) {
        $script:ConstitutionStatus = "warn"
        if (-not $Quiet) {
            Write-Host "CONSTITUTION COVERAGE: $($unreferenced.Count) principles not addressed"
            foreach ($p in $unreferenced) {
                Write-Host "  - $p"
            }
        }
    } else {
        $script:ConstitutionStatus = "pass"
        if (-not $Quiet) { Write-Host "CONSTITUTION COVERAGE: All principles addressed" }
    }
}

function Test-CrossSliceOverlap {
    # LIMITATION: Cross-slice overlap detection is LOCAL-ONLY
    # For cross_repo epics, slices in different repositories cannot be compared
    # because their scope.json files are in separate .gobuildme/ directories.
    # This function only checks slices within the same workspace root.
    # Future enhancement: resolve repo_path from registry to access remote scopes.

    $epicSlug = Get-JsonValue -File $ScopeFile -Key "epic_slug"

    if (-not $epicSlug) {
        $script:OverlapStatus = "skip"
        return  # Not part of an epic
    }

    $registry = Join-Path $WorkspaceRoot ".gobuildme/specs/epics/$epicSlug/slice-registry.yaml"
    $currentSlice = Get-JsonValue -File $ScopeFile -Key "slice_name"

    if (-not (Test-Path $registry)) {
        $script:OverlapStatus = "skip"
        return
    }

    if (-not $Quiet) { Write-Host "CROSS-SLICE CHECK: Validating no scope overlap (local workspace only)..." }

    $overlaps = @()

    # Get all slice names from registry using regex (since YAML parsing may not be available)
    $registryContent = Get-Content $registry -Raw
    $sliceNames = [regex]::Matches($registryContent, '(?m)^\s*slice_name:\s*(.+)$') | ForEach-Object { $_.Groups[1].Value.Trim() }

    foreach ($otherSlice in $sliceNames) {
        if ($otherSlice -eq $currentSlice) { continue }

        $otherScopeFile = Join-Path $WorkspaceRoot ".gobuildme/specs/epics/$epicSlug/$otherSlice/scope.json"
        if (-not (Test-Path $otherScopeFile)) { continue }

        # Skip coarse slices
        $otherPrecision = Get-JsonValue -File $otherScopeFile -Key "scope_precision"
        if ($otherPrecision -ne "refined") {
            if (-not $Quiet) { Write-Host "INFO: Skipping coarse slice '$otherSlice' in overlap check" }
            continue
        }

        # Compare allowed_files
        $currentScope = Get-Content $ScopeFile -Raw | ConvertFrom-Json
        $otherScope = Get-Content $otherScopeFile -Raw | ConvertFrom-Json

        $currentFiles = @($currentScope.allowed_files | Where-Object { $_ })
        $otherFiles = @($otherScope.allowed_files | Where-Object { $_ })

        $fileOverlap = $currentFiles | Where-Object { $_ -in $otherFiles }

        $currentPatterns = @($currentScope.allowed_patterns | Where-Object { $_ })
        $otherPatterns = @($otherScope.allowed_patterns | Where-Object { $_ })

        $patternOverlap = $currentPatterns | Where-Object { $_ -in $otherPatterns }

        if ($fileOverlap -or $patternOverlap) {
            $overlaps += @{
                slice = $otherSlice
                files = $fileOverlap
                patterns = $patternOverlap
            }
        }
    }

    if ($overlaps.Count -gt 0) {
        $script:OverlapStatus = "warn"
        $script:Overlaps = $overlaps
        if (-not $Quiet) {
            Write-Host "WARN: Found scope overlap with other slices (best-effort detection):"
            foreach ($o in $overlaps) {
                Write-Host "  - Slice: $($o.slice), Files: $($o.files -join ', '), Patterns: $($o.patterns -join ', ')"
            }
        }
    } else {
        $script:OverlapStatus = "pass"
        if (-not $Quiet) { Write-Host "CROSS-SLICE CHECK: No overlaps found" }
    }
}

function Get-OverallStatus {
    if ($script:ScopeStatus -eq "fail" -or $script:ConstitutionStatus -eq "fail" -or $script:OverlapStatus -eq "fail") {
        return "fail"
    } elseif ($script:ScopeStatus -eq "warn" -or $script:ConstitutionStatus -eq "warn" -or $script:OverlapStatus -eq "warn") {
        return "warn"
    } elseif ($script:ScopeStatus -eq "skip" -and $script:ConstitutionStatus -eq "skip" -and $script:OverlapStatus -eq "skip") {
        return "skip"
    } else {
        return "pass"
    }
}

function Write-ValidationReport {
    $outputDir = Join-Path $FeatureDir "validation"
    if (-not (Test-Path $outputDir)) {
        New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
    }
    $reportFile = Join-Path $outputDir "slice-consistency-report.json"

    # Build union violations
    $unionViolations = @()
    foreach ($v in $script:Violations) {
        $unionViolations += @{ type = "scope"; detail = $v }
    }
    foreach ($p in $script:Unreferenced) {
        $unionViolations += @{ type = "constitution"; principle = $p }
    }
    foreach ($o in $script:Overlaps) {
        $unionViolations += @{ type = "overlap"; detail = $o }
    }

    $script:OverallStatus = Get-OverallStatus

    $report = @{
        timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
        feature = $Feature
        scope_precision = $script:ScopePrecision
        enforcement_mode = $script:EnforcementMode
        overall_status = $script:OverallStatus
        violations = $unionViolations
        scope_check = @{
            status = $script:ScopeStatus
            files_checked = $script:FilesChecked
            violations = $script:Violations
        }
        constitution_check = @{
            status = $script:ConstitutionStatus
            principles_total = $script:PrinciplesTotal
            principles_addressed = $script:PrinciplesAddressed
            unreferenced = $script:Unreferenced
        }
        cross_slice_check = @{
            status = $script:OverlapStatus
            overlaps = $script:Overlaps
        }
    }

    $report | ConvertTo-Json -Depth 10 | Set-Content $reportFile

    if ($Json) {
        $report | ConvertTo-Json -Depth 10
    }

    if (-not $Quiet) {
        Write-Host "Validation report written to: $reportFile" -ForegroundColor DarkGray
    }
}

# Main execution
if (-not $Quiet) { Write-Host "=== Slice Consistency Validation ===" }

Test-SliceScope
Test-ConstitutionAlignment
Test-CrossSliceOverlap

Write-ValidationReport

if (-not $Quiet) { Write-Host "=== Validation Complete ===" }

# Always exit 0 — slice validation is advisory only
exit 0
