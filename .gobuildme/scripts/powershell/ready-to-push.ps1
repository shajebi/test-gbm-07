#!/usr/bin/env pwsh
# Purpose : Execute the readiness checklist before `/push`.
# Why     : Gives Windows users the same preflight coverage as the bash helper.
# How     : Loads common context and mode first, then invokes format, lint, type,
#           scope-aware tests, security, and branch-status scripts sequentially.

[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'

# Load common.ps1 and feature paths first so mode is known before tests run.
$commonLoaded = $false
$paths = $null
try {
    . "$PSScriptRoot/common.ps1"
    $paths = Get-FeaturePathsEnv
    $commonLoaded = $true
} catch {
    Write-Host "common.ps1 not found — feature-aware checks will be skipped"
}

# Determine workflow mode for mode-specific gate behavior.
$workflowMode = "full"
if ($commonLoaded -and $paths -and $paths.FEATURE_DIR) {
    $modeScript = Join-Path $PSScriptRoot "get-feature-mode.ps1"
    if (Test-Path $modeScript) {
        try {
            $detectedMode = & $modeScript -FeatureDir $paths.FEATURE_DIR 2>$null
            if ($detectedMode -in @("full", "lite", "quickfix")) {
                $workflowMode = $detectedMode
            }
        } catch {
            $workflowMode = "full"
        }
    }
}

$repoRoot = try { Get-RepoRoot } catch { (Get-Location).Path }

function Normalize-GateMode {
    param(
        [Parameter(Mandatory = $true)][string]$Value,
        [Parameter(Mandatory = $true)][string]$DefaultValue
    )
    $normalized = $Value.ToLower().Trim()
    if ($normalized -in @("off", "warn", "block", "strict")) { return $normalized }
    return $DefaultValue
}

# Task completion gate (policy-driven via workflow_enforcement.task_completion_gate).
Write-Host '== Task completion gate =='
$taskGateMode = Normalize-GateMode -Value (Read-WorkflowEnforcementValue -Key "task_completion_gate" -DefaultValue "block") -DefaultValue "block"
if ($taskGateMode -eq "strict") { $taskGateMode = "block" }
if ($commonLoaded -and $paths -and $paths.FEATURE_DIR) {
    $tasksFile = Join-Path $paths.FEATURE_DIR "tasks.md"
    if (Test-Path $tasksFile) {
        $taskLines = @(Select-String -Path $tasksFile -Pattern '^- \[[ x]\]' -SimpleMatch:$false -ErrorAction SilentlyContinue)
        $completeLines = @(Select-String -Path $tasksFile -Pattern '^- \[x\]' -SimpleMatch:$false -ErrorAction SilentlyContinue)
        $incompleteLines = @(Select-String -Path $tasksFile -Pattern '^- \[ \]' -SimpleMatch:$false -ErrorAction SilentlyContinue)
        $totalTasks = $taskLines.Count
        $completedTasks = $completeLines.Count
        $incompleteTasks = $incompleteLines.Count
        Write-Host "Task summary: total=$totalTasks completed=$completedTasks incomplete=$incompleteTasks mode=$taskGateMode"

        if ($incompleteTasks -gt 0) {
            Write-Host "Incomplete tasks:"
            $incompleteLines | ForEach-Object { Write-Host "  - $($_.Line)" }
            switch ($taskGateMode) {
                "block" {
                    Write-Host "ERROR: Ready-to-push blocked by task_completion_gate=block ($incompleteTasks incomplete task(s))."
                    exit 1
                }
                "warn" { Write-Warning "task_completion_gate=warn ($incompleteTasks incomplete task(s)); continuing." }
                "off" { Write-Host "INFO: task_completion_gate=off ($incompleteTasks incomplete task(s)); continuing." -ForegroundColor Yellow }
            }
        } else {
            Write-Host "Task completion gate passed."
        }
    } else {
        switch ($taskGateMode) {
            "block" {
                Write-Host "ERROR: Task completion gate blocked: tasks.md not found at '$tasksFile'."
                exit 1
            }
            "warn" { Write-Warning "tasks.md not found at '$tasksFile' (task_completion_gate=warn); continuing." }
            "off" { Write-Host "INFO: tasks.md not found at '$tasksFile' (task_completion_gate=off); continuing." -ForegroundColor Yellow }
        }
    }
} else {
    Write-Host "Skipped (feature context unavailable)"
}

Write-Host '== Pre-commit: format =='; & "$PSScriptRoot/run-format.ps1"

# Code quality gate (lint + type-check) — driven by workflow_enforcement.code_quality_gate.
$codeQualityGate = Read-WorkflowEnforcementValue "code_quality_gate" "warn"
Write-Host "== Code quality gate (code_quality_gate=$codeQualityGate) =="
if ($codeQualityGate -eq "off") {
    Write-Host "Skipped (code_quality_gate=off)"
} else {
    $cqFailed = $false
    $cqRan = $false
    Write-Host '== Lint =='
    $lintScript = Join-Path $PSScriptRoot "run-lint.ps1"
    if (Test-Path $lintScript) {
        $cqRan = $true
        & $lintScript
        if ($LASTEXITCODE -ne 0) { $cqFailed = $true; Write-Host "Lint failed (exit $LASTEXITCODE)" }
    } else { Write-Host "run-lint.ps1 not found — skipped" }
    Write-Host '== Type check =='
    $tcScript = Join-Path $PSScriptRoot "run-type-check.ps1"
    if (Test-Path $tcScript) {
        $cqRan = $true
        & $tcScript
        if ($LASTEXITCODE -ne 0) { $cqFailed = $true; Write-Host "Type check failed (exit $LASTEXITCODE)" }
    } else { Write-Host "run-type-check.ps1 not found — skipped" }
    if ($cqFailed) {
        if ($codeQualityGate -eq "block") {
            Write-Host "ERROR: Code quality checks failed (code_quality_gate=block)."
            exit 1
        } else {
            Write-Warning "Code quality checks failed (code_quality_gate=warn)."
        }
    } elseif (-not $cqRan) {
        if ($codeQualityGate -eq "block") {
            Write-Host "ERROR: No lint/type-check scripts found (code_quality_gate=block). Install run-lint.ps1 and/or run-type-check.ps1."
            exit 1
        } else {
            Write-Warning "No lint/type-check scripts found — code quality checks skipped."
        }
    } else {
        Write-Host "Code quality checks passed."
    }
}

# Tests: scope-aware scoped-first strategy in full mode; full suite otherwise.
Write-Host '== Tests =='
$scopeFile = $null
if ($commonLoaded -and $paths -and $paths.FEATURE_DIR) {
    $scopeFile = Join-Path $paths.FEATURE_DIR "scope.json"
}

$scopeRiskThreshold = 10
$ranScopedTests = $false
$scopedTestExit = 0

if ($workflowMode -eq "full" -and $scopeFile -and (Test-Path $scopeFile)) {
    # Parse allowed_files from scope.json
    $scopeData = Get-Content $scopeFile -Raw -ErrorAction SilentlyContinue | ConvertFrom-Json -ErrorAction SilentlyContinue
    $allowedFiles = if ($scopeData -and $scopeData.allowed_files) { $scopeData.allowed_files } else { @() }
    $fileCount = $allowedFiles.Count

    if ($fileCount -gt 0 -and $fileCount -lt $scopeRiskThreshold) {
        Write-Host "Full-mode scoped-first strategy: $fileCount file(s) in scope.json — running targeted tests."

        # Derive test paths: look for test files co-located with allowed source files.
        $testPaths = [System.Collections.Generic.List[string]]::new()
        foreach ($srcFile in $allowedFiles) {
            $srcDir = Split-Path -Parent $srcFile
            if (Test-Path $srcDir) {
                $patterns = @("test_*.py","*_test.py","*.test.ts","*.spec.ts","*.test.js","*.spec.js","*_test.go")
                foreach ($p in $patterns) {
                    Get-ChildItem -Path $srcDir -Recurse -Filter $p -Depth 2 -ErrorAction SilentlyContinue |
                        ForEach-Object { if (-not $testPaths.Contains($_.FullName)) { $testPaths.Add($_.FullName) } }
                }
            }
        }

        if ($testPaths.Count -gt 0) {
            Write-Host "Scoped test targets: $($testPaths -join ' ')"
            $configuredScoped = Invoke-TestRunnerContract -Kind "scoped" -Paths $testPaths
            if ($configuredScoped -and [int]$configuredScoped.ExitCode -ne 3 -and [int]$configuredScoped.ExitCode -ne 4) {
                $scopedTestExit = [int]$configuredScoped.ExitCode
                $ranScopedTests = $true
            }
            $npxAvailable     = Get-Command npx     -ErrorAction SilentlyContinue
            $goAvailable      = Get-Command go      -ErrorAction SilentlyContinue
            $pythonCmd = if (Test-Path ".venv/Scripts/python.exe") {
                ".venv/Scripts/python.exe"
            } elseif (Test-Path ".venv/bin/python") {
                ".venv/bin/python"
            } elseif (Get-Command python3 -ErrorAction SilentlyContinue) {
                "python3"
            } elseif (Get-Command python -ErrorAction SilentlyContinue) {
                "python"
            } else {
                $null
            }

            if ($pythonCmd) {
                & $pythonCmd -m pytest --version 2>$null | Out-Null
            }

            if (-not $ranScopedTests -and $pythonCmd -and $LASTEXITCODE -eq 0) {
                & $pythonCmd -m pytest @testPaths -q 2>&1
                $scopedTestExit = $LASTEXITCODE
                $ranScopedTests = $true
            } elseif (-not $ranScopedTests -and $goAvailable -and ($testPaths -match '_test\.go$').Count -gt 0) {
                $pkgDirs = $testPaths | ForEach-Object { Split-Path -Parent $_ } | Sort-Object -Unique
                & go test @pkgDirs 2>&1
                $scopedTestExit = $LASTEXITCODE
                $ranScopedTests = $true
            } elseif (-not $ranScopedTests -and $npxAvailable) {
                & npx jest @testPaths --passWithNoTests 2>&1
                $scopedTestExit = $LASTEXITCODE
                $ranScopedTests = $true
            } elseif (-not $ranScopedTests) {
                Write-Host "No supported scoped test runner found — falling back to full suite."
            }
        } else {
            Write-Host "No co-located test files found for scoped files — falling back to full suite."
        }
    } else {
        Write-Host "Scope has $fileCount file(s) — risk threshold ($scopeRiskThreshold) exceeded or scope empty, running full suite."
    }
}

if ($ranScopedTests -and $scopedTestExit -eq 0) {
    Write-Host "✅ Scoped tests passed — full suite skipped (scope-first strategy)."
} else {
    if ($ranScopedTests -and $scopedTestExit -ne 0) {
        Write-Host "⚠️  Scoped tests failed (exit=$scopedTestExit) — escalating to full suite."
    }
    & "$PSScriptRoot/run-tests.ps1" -Json:$false
    if ($LASTEXITCODE -ne 0) {
        Write-Host "ERROR: Full test suite failed (exit=$LASTEXITCODE)."
        exit 1
    }
}

# Coverage gate (policy-driven via workflow_enforcement.coverage_gate_mode).
Write-Host '== Coverage gate =='
$coverageGateMode = (Read-WorkflowEnforcementValue -Key "coverage_gate_mode" -DefaultValue "warn")
switch ($coverageGateMode.ToLower().Trim()) {
    "off" { $coverageGateMode = "off" }
    "warn" { $coverageGateMode = "warn" }
    "strict" { $coverageGateMode = "strict" }
    default { $coverageGateMode = "warn" }
}
if ($coverageGateMode -eq "off") {
    Write-Host "Coverage gate disabled (coverage_gate_mode=off)."
} else {
    $coverageScript = Join-Path $PSScriptRoot "validate-coverage.ps1"
    if (Test-Path $coverageScript) {
        & $coverageScript
        $coverageExit = $LASTEXITCODE
        if ($coverageExit -ne 0) {
            switch ($coverageGateMode) {
                "strict" {
                    Write-Host "ERROR: Coverage validation failed (coverage_gate_mode=strict)."
                    exit 1
                }
                "warn" {
                    Write-Warning "Coverage validation failed (coverage_gate_mode=warn); continuing."
                }
            }
        }
    } else {
        switch ($coverageGateMode) {
            "strict" {
                Write-Host "ERROR: Coverage script missing at '$coverageScript' (coverage_gate_mode=strict)."
                exit 1
            }
            "warn" {
                Write-Warning "Coverage script missing at '$coverageScript' (coverage_gate_mode=warn)."
            }
        }
    }
}

Write-Host '== Security =='; & "$PSScriptRoot/security-scan.ps1"
Write-Host '== Branch status =='; & "$PSScriptRoot/branch-status.ps1"

# Clean delivery history gate (WIP/progress/fixup classifier).
Write-Host '== Delivery history cleanliness =='
$historyGateExit = 0
$historyGateStatus = "unknown"
$historyGateOutput = ""
if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
    $historyGateOutput = (& gobuildme harness clean-delivery-history --check-only --base-branch auto --json 2>&1 | Out-String)
    $historyGateExit = $LASTEXITCODE
} else {
    $harnessWrapper = Join-Path $PSScriptRoot "gbm-harness.ps1"
    if (Test-Path $harnessWrapper) {
        $historyGateOutput = (& $harnessWrapper clean-delivery-history --check-only --base-branch auto --json 2>&1 | Out-String)
        $historyGateExit = $LASTEXITCODE
    } else {
        Write-Host "Harness CLI unavailable - skipping clean-history gate"
        $historyGateExit = 0
    }
}

if ($historyGateOutput) {
    Write-Host $historyGateOutput.TrimEnd()
    try {
        $payload = $historyGateOutput | ConvertFrom-Json -ErrorAction Stop
        if ($payload.status) { $historyGateStatus = [string]$payload.status }
    } catch {
        $historyGateStatus = "unknown"
    }
}

if ($historyGateExit -ne 0) {
    if ($historyGateStatus -eq "dirty") {
        switch ($workflowMode) {
            "full" {
                Write-Host "ERROR: Dirty delivery history detected in full mode."
                Write-Host "Run 'gobuildme harness clean-delivery-history --non-interactive' or clean commits manually."
                exit 1
            }
            "lite" {
                Write-Host "ERROR: Dirty delivery history detected in lite mode."
                Write-Host "Run 'gobuildme harness clean-delivery-history --non-interactive' or clean commits manually."
                exit 1
            }
            "quickfix" {
                Write-Host "INFO: Dirty delivery history detected (quickfix mode advisory only)." -ForegroundColor Yellow
            }
        }
    } else {
        switch ($workflowMode) {
            "full" {
                Write-Host "ERROR: Clean-history gate failed (status=$historyGateStatus)."
                exit 1
            }
            "lite" {
                Write-Host "ERROR: Clean-history gate failed (status=$historyGateStatus)."
                exit 1
            }
            "quickfix" {
                Write-Host "INFO: Clean-history gate execution failed (status=$historyGateStatus)." -ForegroundColor Yellow
            }
        }
    }
}

# Worktree/task branch completeness gate (full/lite block, quickfix advisory).
Write-Host '== Task worktree completeness =='
$activeTaskBranches = (& git for-each-ref --format='%(refname:short)' refs/heads/gbm/task/ 2>$null | Out-String).Trim()
if ($activeTaskBranches) {
    Write-Host "Detected pending task branches:"
    $activeTaskBranches -split "`n" | ForEach-Object { if ($_.Trim()) { Write-Host "  - $($_.Trim())" } }
    switch ($workflowMode) {
        "full" {
            Write-Host "ERROR: Pending gbm/task/* branches must be integrated or cleaned before push."
            exit 1
        }
        "lite" {
            Write-Host "ERROR: Pending gbm/task/* branches must be integrated or cleaned before push."
            exit 1
        }
        "quickfix" { Write-Host "INFO: Pending gbm/task/* branches detected (quickfix advisory only)." -ForegroundColor Yellow }
    }
} else {
    Write-Host "No pending gbm/task/* branches detected."
}

# Harness finalization commit gate (full and lite modes).
Write-Host '== Harness finalization state =='
if (($workflowMode -eq "full" -or $workflowMode -eq "lite") -and $commonLoaded -and $paths -and $paths.CURRENT_BRANCH) {
    $finalizationExit = 0
    $finalizationOutput = ""
    if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
        $finalizationOutput = (& gobuildme harness finalize-delivery $paths.CURRENT_BRANCH --check-only --json 2>&1 | Out-String)
        $finalizationExit = $LASTEXITCODE
    } else {
        $harnessWrapper = Join-Path $PSScriptRoot "gbm-harness.ps1"
        if (Test-Path $harnessWrapper) {
            $finalizationOutput = (& $harnessWrapper finalize-delivery $paths.CURRENT_BRANCH --check-only --json 2>&1 | Out-String)
            $finalizationExit = $LASTEXITCODE
        } else {
            Write-Host "Harness CLI unavailable - skipping finalization gate"
            $finalizationExit = 0
        }
    }

    if ($finalizationOutput) {
        Write-Host $finalizationOutput.TrimEnd()
    }

    if ($finalizationExit -ne 0) {
        Write-Host "ERROR: Harness finalization commit is missing or stale."
        Write-Host "Run 'gobuildme harness finalize-delivery $($paths.CURRENT_BRANCH) --auto-commit' and retry push."
        exit 1
    }
} else {
    switch ($workflowMode) {
        "lite" { Write-Host "Skipped in lite mode (feature context unavailable)." }
        "quickfix" { Write-Host "Skipped in quickfix mode (advisory workflow)." }
        default { Write-Host "Skipped (feature context unavailable)." }
    }
}

# Slice scope consistency validation — advisory in full/lite, skipped for quickfix.
Write-Host '== Slice scope validation =='
if ($commonLoaded) {
    if ($workflowMode -eq 'quickfix') {
        Write-Host "  Skipped ($workflowMode mode - PR slicing is quickfix advisory only)"
    } else {
        $sliceScopeFile = if ($paths -and $paths.FEATURE_DIR) { Join-Path $paths.FEATURE_DIR "scope.json" } else { $null }
        if ($sliceScopeFile -and (Test-Path $sliceScopeFile)) {
            $validatorScript = Join-Path $PSScriptRoot "validate-slice-consistency.ps1"
            if (Test-Path $validatorScript) {
                $validationOutput = ""
                try {
                    $featureName = if ($paths -and $paths.CURRENT_BRANCH) { $paths.CURRENT_BRANCH } else { & git rev-parse --abbrev-ref HEAD 2>$null }
                    $validationOutput = & $validatorScript -Feature $featureName 2>&1 | Out-String
                    Write-Host $validationOutput
                } catch {
                    Write-Host "Validation script failed: $_"
                }

                if ($validationOutput -match 'violation|WARN|out.of.scope') {
                    Write-Warning "Slice scope violations detected (advisory only)."
                } else {
                    Write-Host "Scope consistency check passed."
                }
            } else {
                Write-Host "Slice validation script not found - skipping"
            }
        } else {
            Write-Host "No scope.json found - slice validation skipped (standalone feature or not yet refined)"
        }
    }
} else {
    Write-Host "Skipped (common.ps1 not loaded)"
}

# Advisory PRD presence (non-blocking)
Write-Host '== PRD status =='
if ($commonLoaded) {
    if (Test-Path $paths.PRD) {
        Write-Host "PRD found: $($paths.PRD)"
    } else {
        Write-Host "PRD not found for current feature ($($paths.FEATURE_DIR)) — optional unless changing user behavior/commitments."
    }
} else {
    Write-Host "Skipped (common.ps1 not loaded)"
}

# Architecture lifecycle gate chain (validation + freshness, mode-aware severity).
# Honors workflow_enforcement.architecture_gate_mode (off|warn|block, default warn).
Write-Host '== Architecture gate chain =='

$archGateMode = Read-WorkflowEnforcementValue "architecture_gate_mode" "warn"
$archGateValidation = "skipped"
$archGateFreshness  = "skipped"
$archGateOverall    = "pass"

if ($archGateMode -eq "off") {
    Write-Host "Skipped (architecture_gate_mode=off)"
} elseif ($commonLoaded) {
    $gbmRootPush = try { Get-GoBuildMeRoot } catch { $null }
    $archDirs = $null
    if ($gbmRootPush) {
        $archPath = Join-Path $gbmRootPush ".gobuildme/docs/technical/architecture"
        $archDirs = if (Test-Path $archPath) { Get-ChildItem $archPath -Filter "*.md" -ErrorAction SilentlyContinue | Select-Object -First 1 } else { $null }
    }

    # Step 1: Validation — run validator when available, else fallback to docs presence.
    $archValidateScript = Join-Path $repoRoot ".gobuildme/scripts/powershell/validate-architecture.ps1"
    if (Test-Path $archValidateScript) {
        $archValidateOutput = & $archValidateScript 2>&1
        $archValidateExit = $LASTEXITCODE
        Write-Host $archValidateOutput
        if ($archValidateExit -eq 0) {
            $archGateValidation = "pass"
        } else {
            $archGateValidation = "fail"
            if ($archGateMode -eq "block") { $archGateOverall = "fail" } else { $archGateOverall = "warn" }
        }
    } elseif ($archDirs) {
        Write-Host "  validation: architecture docs present (fallback: validator script missing)"
        $archGateValidation = "pass"
    } else {
        Write-Host "  validation: no architecture docs found"
        $archGateValidation = "fail"
        if ($archGateMode -eq "block") { $archGateOverall = "fail" } else { $archGateOverall = "warn" }
    }

    # Step 2: Freshness — run freshness script if available.
    $archFreshnessScript = Join-Path $repoRoot ".gobuildme/scripts/powershell/check-architecture-freshness.ps1"
    if (Test-Path $archFreshnessScript) {
        $archFreshnessOutput = & $archFreshnessScript 2>&1
        $archFreshnessExit = $LASTEXITCODE
        Write-Host $archFreshnessOutput
        if ($archFreshnessExit -eq 0) {
            # Distinguish CURRENT (genuine pass) from UNKNOWN (no baseline — exits 0 by default).
            $outputStr = "$archFreshnessOutput"
            if ($outputStr -match "^UNKNOWN:") {
                if (Test-ArchitectureBaselineRequired -Root $repoRoot) {
                    $archGateFreshness = "unknown"
                    Write-Host "  Architecture freshness: UNKNOWN — run /gbm.architecture to establish baseline."
                    if ($archGateOverall -ne "fail") { $archGateOverall = "warn" }
                } else {
                    $archGateFreshness = "skipped"
                    Write-Host "  Architecture freshness: deferred for greenfield repo without source/manifests."
                }
            } else {
                $archGateFreshness = "pass"
            }
        } else {
            $archGateFreshness = "fail"
            if ($archGateMode -eq "block") {
                $archGateOverall = "fail"
            } else {
                Write-Warning "Architecture freshness check failed (architecture_gate_mode=$archGateMode)."
                if ($archGateOverall -ne "fail") { $archGateOverall = "warn" }
            }
        }
    } else {
        Write-Host "  freshness: check-architecture-freshness.ps1 not found — skipped"
        $archGateFreshness = "skipped"
    }

    # Emit architecture gate telemetry event (fire-and-forget; stage=push).
    $eventData = @{
        stage         = "push"
        validation    = $archGateValidation
        freshness     = $archGateFreshness
        overall       = $archGateOverall
        workflow_mode = $workflowMode
    } | ConvertTo-Json -Compress
    $telemetryScript = Join-Path $repoRoot ".gobuildme/scripts/powershell/get-telemetry-context.ps1"
    if (Test-Path $telemetryScript) {
        try {
            & $telemetryScript -TrackEvent -EventType "arch_gate" -EventData $eventData -Quiet 2>$null | Out-Null
        } catch {
            # fire-and-forget: suppress errors
        }
    }
} else {
    Write-Host "  Skipped (common.ps1 not loaded)"
}

if ($archGateOverall -eq "fail") {
    Write-Host "ERROR: Architecture gate failed (mode: $workflowMode). Fix validation/freshness issues before pushing."
    exit 1
}

# Multi-root ambiguity advisory (non-blocking — informational only).
Write-Host '== Root ambiguity check =='
if ($commonLoaded) {
    $rootCount = 0
    $searchDir = (Get-Location).Path
    while ($searchDir -ne [System.IO.Path]::GetPathRoot($searchDir)) {
        if (Test-Path (Join-Path $searchDir ".gobuildme/manifest.json") -PathType Leaf) {
            $rootCount++
        }
        $searchDir = Split-Path $searchDir -Parent
    }
    if ($rootCount -gt 1) {
        Write-Warning "Root ambiguity: $rootCount candidate .gobuildme/ roots detected."
        Write-Host "   Set GOBUILDME_TARGET_ROOT or GOBUILDME_WORKSPACE_ROOT to suppress this warning."
    } else {
        Write-Host "No root ambiguity detected."
    }
} else {
    Write-Host "Skipped (common.ps1 not loaded)"
}

# Surface drift check — ensures command files match the installed template set.
Write-Host '== Command surface drift =='
$surfaceDriftScript = Join-Path $repoRoot ".gobuildme/scripts/powershell/check-surface-drift.ps1"
if (Test-Path $surfaceDriftScript) {
    $surfaceDriftExit = 0
    try {
        & $surfaceDriftScript -ProjectRoot $repoRoot
        $surfaceDriftExit = $LASTEXITCODE
    } catch {
        Write-Host "Surface drift check failed: $_"
        $surfaceDriftExit = 1
    }

    if ($surfaceDriftExit -ne 0) {
        switch ($workflowMode) {
            "full" {
                Write-Host "ERROR: Surface drift detected in full mode — run 'gobuildme upgrade' to restore missing command files."
                exit 1
            }
            "lite" {
                Write-Host "ERROR: Surface drift detected in lite mode — run 'gobuildme upgrade' to restore missing command files."
                exit 1
            }
            "quickfix" {
                Write-Host "INFO: Surface drift detected (quickfix advisory only)." -ForegroundColor Yellow
            }
        }
    }
} else {
    Write-Host "Skipped (check-surface-drift.ps1 not found)"
}

# Command↔skill drift check — validates mode/persona-required skill bindings.
Write-Host '== Command↔skill drift =='
$skillDriftScript = Join-Path $repoRoot ".gobuildme/scripts/powershell/check-command-skill-drift.ps1"
if (Test-Path $skillDriftScript) {
    $skillDriftExit = 0
    try {
        if ($paths -and $paths.FEATURE_DIR) {
            & $skillDriftScript -ProjectRoot $repoRoot -FeatureDir $paths.FEATURE_DIR -Mode $workflowMode
        } else {
            & $skillDriftScript -ProjectRoot $repoRoot -Mode $workflowMode
        }
        $skillDriftExit = $LASTEXITCODE
    } catch {
        Write-Host "Command↔skill drift check failed: $_"
        $skillDriftExit = 1
    }

    if ($skillDriftExit -ne 0) {
        switch ($workflowMode) {
            "full" {
                Write-Host "ERROR: Required command↔skill bindings are missing/stale in full mode."
                Write-Host "Install missing skills or run 'gobuildme upgrade --templates' and retry."
                exit 1
            }
            "lite" {
                Write-Host "ERROR: Required command↔skill bindings are missing/stale in lite mode."
                Write-Host "Install missing skills or run 'gobuildme upgrade --templates' and retry."
                exit 1
            }
            "quickfix" {
                Write-Host "INFO: Command↔skill drift detected (quickfix advisory only)." -ForegroundColor Yellow
            }
        }
    }
} else {
    Write-Host "Skipped (check-command-skill-drift.ps1 not found)"
}

# Evidence gate — ensures passed verification items have verification_evidence (policy-driven).
Write-Host "== Evidence coverage gate =="
$evidenceGate = Read-WorkflowEnforcementValue "evidence_gate" "warn"
if ($evidenceGate -eq "off") {
    Write-Host "Skipped (evidence_gate=off)"
} else {
$featureSlug = if ($commonLoaded -and $paths -and $paths.CURRENT_BRANCH) { $paths.CURRENT_BRANCH } else {
    try { git rev-parse --abbrev-ref HEAD 2>$null } catch { "unknown" }
}
$safeFeatureSlug = $featureSlug -replace '[^A-Za-z0-9_.-]', '_'
$evidenceTmp = Join-Path ([System.IO.Path]::GetTempPath()) "gbm_evidence_${safeFeatureSlug}_$([System.Guid]::NewGuid().ToString('N')).json"

$evidenceExit = 0
try {
    if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
        & gobuildme harness verify-status $featureSlug --evidence-check --json > $evidenceTmp 2>$null
        $evidenceExit = $LASTEXITCODE
    } elseif (Test-Path ".gobuildme/scripts/powershell/gbm-harness.ps1") {
        & pwsh -File ".gobuildme/scripts/powershell/gbm-harness.ps1" verify-status $featureSlug --evidence-check --json > $evidenceTmp 2>$null
        $evidenceExit = $LASTEXITCODE
    } else {
        $evidenceExit = 3
    }
} catch {
    $evidenceExit = 1
}

if ($evidenceExit -eq 0) {
    Write-Host "Evidence coverage check passed — all passed verification item(s) have verification_evidence."
} elseif ($evidenceExit -eq 2) {
    $uncoveredCount = try {
        $jsonContent = Get-Content -Raw -Path $evidenceTmp | ConvertFrom-Json
        $jsonContent.count
    } catch { "?" }
    if ($evidenceGate -eq "block") {
        Write-Host "ERROR: $uncoveredCount passed verification item(s) missing verification_evidence (evidence_gate=block)."
        Write-Host "Add verification_evidence to each passed verification item in verification-matrix.json, or set evidence_gate: warn."
        Remove-Item -Path $evidenceTmp -ErrorAction SilentlyContinue
        exit 1
    } else {
        Write-Warning "$uncoveredCount passed verification item(s) missing verification_evidence (evidence_gate=warn). Add verification_evidence to each passed verification item."
    }
} elseif ($evidenceExit -eq 3) {
    if ($evidenceGate -eq "block") {
        Write-Host "ERROR: Evidence check unavailable (no gobuildme CLI / wrapper found) and evidence_gate=block."
        Remove-Item -Path $evidenceTmp -ErrorAction SilentlyContinue
        exit 1
    } else {
        Write-Warning "Evidence check unavailable (no gobuildme CLI / wrapper) — proceeding (evidence_gate=warn)."
    }
} else {
    if ($evidenceGate -eq "block") {
        Write-Host "ERROR: Evidence check failed (evidence_gate=block). Fix CLI/wrapper setup or set evidence_gate: warn."
        Remove-Item -Path $evidenceTmp -ErrorAction SilentlyContinue
        exit 1
    } else {
        Write-Warning "Evidence check failed or unavailable — proceeding (evidence_gate=warn)."
    }
}
Remove-Item -Path $evidenceTmp -ErrorAction SilentlyContinue
} # end: evidence_gate != off

# Proof-of-truth gate — ensures proof-required verification items have passing proofs or valid waivers.
Write-Host "== Proof-of-truth gate =="
$proofOfTruthGate = Normalize-GateMode -Value (Read-WorkflowEnforcementValue -Key "proof_of_truth_gate" -DefaultValue "warn") -DefaultValue "warn"
if ($proofOfTruthGate -eq "off") {
    Write-Host "Skipped (proof_of_truth_gate=off)"
} elseif ($workflowMode -eq "quickfix") {
    Write-Host "Skipped (quickfix mode — proof-of-truth is full-mode only)"
} else {
    $proofExit = 0
    $proofOutput = ""
    try {
        if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
            $proofOutput = (& gobuildme governance run --gate proof_of_truth_gate --json `
                --feature $featureSlug --workflow-mode $workflowMode 2>&1 | Out-String)
            $proofExit = $LASTEXITCODE
        } else {
            Write-Host "INFO: gobuildme CLI not available — proof-of-truth gate skipped."
            $proofExit = 0
        }
    } catch {
        $proofExit = 1
    }

    if ($proofExit -ne 0) {
        switch ($proofOfTruthGate) {
            "block" {
                Write-Host "ERROR: Proof-of-truth gate failed (proof_of_truth_gate=block)." -ForegroundColor Red
                Write-Host "Ensure all proof-required verification items have passing proofs or valid waivers."
                if ($proofOutput) { Write-Host $proofOutput.TrimEnd() }
                exit 1
            }
            "warn" {
                Write-Warning "Proof-of-truth gate failed (proof_of_truth_gate=warn)."
                if ($proofOutput) { Write-Host $proofOutput.TrimEnd() }
            }
        }
    } else {
        Write-Host "Proof-of-truth gate passed."
    }
}

# Runtime reality gate — ensures declared executable end-state suites produced
# current-HEAD runtime proof before review/push can claim success.
Write-Host "== Runtime reality gate =="
$runtimeRealityGate = Normalize-GateMode -Value (Read-WorkflowEnforcementValue -Key "runtime_reality_gate_mode" -DefaultValue "warn") -DefaultValue "warn"
if ($runtimeRealityGate -eq "off") {
    Write-Host "Skipped (runtime_reality_gate_mode=off)"
} elseif ($workflowMode -eq "quickfix") {
    Write-Host "Skipped (quickfix mode — runtime reality is full/lite only)"
} else {
    $runtimeExit = 0
    $runtimeOutput = ""
    try {
        if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
            $runtimeOutput = (& gobuildme governance run --gate runtime_reality_gate_mode --json `
                --feature $featureSlug --workflow-mode $workflowMode 2>&1 | Out-String)
            $runtimeExit = $LASTEXITCODE
        } else {
            Write-Host "INFO: gobuildme CLI not available — runtime reality gate skipped."
            $runtimeExit = 0
        }
    } catch {
        $runtimeExit = 1
    }

    if ($runtimeExit -ne 0) {
        switch ($runtimeRealityGate) {
            "block" {
                Write-Host "ERROR: Runtime reality gate failed (runtime_reality_gate_mode=block)." -ForegroundColor Red
                Write-Host "Ensure validation/runtime-reality.json exists and proves every declared executable end-state suite for the current HEAD."
                if ($runtimeOutput) { Write-Host $runtimeOutput.TrimEnd() }
                exit 1
            }
            "warn" {
                Write-Warning "Runtime reality gate failed (runtime_reality_gate_mode=warn)."
                if ($runtimeOutput) { Write-Host $runtimeOutput.TrimEnd() }
            }
        }
    } else {
        Write-Host "Runtime reality gate passed."
    }
}

Write-Host "== Policy compliance gate =="
try {
    $policyOutput = gobuildme policies validate --json 2>$null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Policy compliance check passed."
    } elseif ($LASTEXITCODE -eq 1) {
        $verdict = ($policyOutput | ConvertFrom-Json).verdict
        if ($verdict -eq "NON_COMPLIANT") {
            Write-Host "ERROR: Policy compliance check failed (NON_COMPLIANT). Resolve block-enforcement violations before pushing." -ForegroundColor Red
            Write-Host "Run: gobuildme policies validate"
            exit 1
        } else {
            Write-Host "WARNING: Policy compliance issues detected ($verdict). Review with: gobuildme policies validate" -ForegroundColor Yellow
        }
    } else {
        Write-Host "Policy compliance check unavailable - proceeding."
    }
} catch {
    Write-Host "Skipped (gobuildme CLI not available)"
}

# ---------------------------------------------------------------------------
# Governance runner — canonical gate evaluation (single source of truth).
#
# The inline gate checks above (task_completion, code_quality, coverage,
# evidence, architecture, policy) duplicate logic that now lives in the
# Python governance runner.  They are kept for backward-compatibility with
# environments that lack the gobuildme CLI.  When the CLI is available, the
# governance runner provides an authoritative second opinion and will block
# if any gate with a Python evaluator fails in blocking mode.
#
# TODO(future): Migrate inline gate sections above to rely solely on the
# governance runner output, removing the duplicated shell logic.
# ---------------------------------------------------------------------------
Write-Host "== Governance runner (canonical gate evaluation) =="
$govExit = 0
if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
    $govFeature = if ($featureSlug) { $featureSlug } elseif ($commonLoaded -and $paths -and $paths.CURRENT_BRANCH) { $paths.CURRENT_BRANCH } else {
        try { git rev-parse --abbrev-ref HEAD 2>$null } catch { "" }
    }
    $govArgs = @("governance", "run", "--json")
    if ($govFeature) {
        $govArgs += @("--feature", $govFeature)
    }
    if ($workflowMode) {
        $govArgs += @("--workflow-mode", $workflowMode)
    }

    $govOutput = ""
    try {
        $govOutput = (& gobuildme @govArgs 2>&1 | Out-String)
        $govExit = $LASTEXITCODE
    } catch {
        Write-Host "ERROR: Governance runner execution failed: $_" -ForegroundColor Red
        exit 1
    }

    if (-not $govOutput -and $govExit -ne 0) {
        Write-Host "ERROR: Governance runner execution failed without diagnostic output." -ForegroundColor Red
        exit 1
    }

    if ($govOutput) {
        Write-Host $govOutput.TrimEnd()
        $govBlocking = "?"
        try {
            $govPayload = $govOutput | ConvertFrom-Json -ErrorAction Stop
            $govBlocking = $govPayload.blocking_count
        } catch {
            $govBlocking = "?"
        }

        if ($govExit -ne 0) {
            Write-Host "ERROR: Governance runner detected $govBlocking blocking gate failure(s)." -ForegroundColor Red
            Write-Host "Run 'gobuildme governance run' for details."
            exit 1
        } else {
            Write-Host "Governance runner passed (0 blocking failures)."
        }
    } else {
        Write-Host "WARNING: Governance runner produced no output — proceeding with inline gate results."
    }
} else {
    Write-Host "Skipped (gobuildme CLI not available — relying on inline gate checks above)"
}

Write-Host "`nAll checks executed. Review outputs above; if clean, you're ready to push."
