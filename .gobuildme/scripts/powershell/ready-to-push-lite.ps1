#!/usr/bin/env pwsh
# Purpose : Run lightweight preflight checks for lite/quickfix workflows.
# Why     : Provides essential quality gates (lint, type-check, targeted tests)
#           without the full test suite or security scans of ready-to-push.ps1.
# How     : Runs lint and type-check always, then tests only changed test files.

[CmdletBinding()]
param()
$ErrorActionPreference = 'Continue'

# Output styling
function Write-Header($text) {
    Write-Host ""
    Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Cyan
    Write-Host $text -ForegroundColor Cyan -NoNewline
    Write-Host ""
    Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Cyan
}

function Write-Success($text) { Write-Host "✅ $text" -ForegroundColor Green }
function Write-Failure($text) { Write-Host "❌ $text" -ForegroundColor Red }
function Write-Warning($text) { Write-Host "⚠️  $text" -ForegroundColor Yellow }
function Write-Info($text) { Write-Host "ℹ️  $text" -ForegroundColor Cyan }

Write-Header "Lite Preflight Checks"

# === Check for Uncommitted Changes ===
Write-Host "`n== Uncommitted Changes Check ==" -ForegroundColor White
$uncommitted = git status --porcelain 2>$null
if ($uncommitted) {
    Write-Failure "Uncommitted changes detected:"
    git status --short
    Write-Host ""
    Write-Warning "Please commit or stash your changes before running preflight."
    Write-Warning "The preflight tests committed code, not your working directory."
    exit 1
} else {
    Write-Success "Working directory is clean"
}

# Determine lite vs quickfix for advisory wording.
$workflowMode = "lite"
$commonScript = Join-Path $PSScriptRoot "common.ps1"
if (Test-Path $commonScript) {
    try {
        . $commonScript
        $paths = Get-FeaturePathsEnv
        if ($paths -and $paths.FEATURE_DIR) {
            $modeScript = Join-Path $PSScriptRoot "get-feature-mode.ps1"
            if (Test-Path $modeScript) {
                $detectedMode = & $modeScript -FeatureDir $paths.FEATURE_DIR 2>$null
                if ($detectedMode -in @("lite", "quickfix")) { $workflowMode = $detectedMode }
            }
        }
    } catch {
        $workflowMode = "lite"
    }
}

if ($workflowMode -eq "lite") {
    $fullPreflight = Join-Path $PSScriptRoot "ready-to-push.ps1"
    if (Test-Path $fullPreflight) {
        Write-Host "`n== Strict Lite Delegation ==" -ForegroundColor White
        Write-Success "Lite mode uses full preflight enforcement"
        & $fullPreflight
        exit $LASTEXITCODE
    }
    Write-Host "`n== Strict Lite Delegation ==" -ForegroundColor White
    Write-Failure "Lite mode requires .gobuildme/scripts/powershell/ready-to-push.ps1 for full late-phase enforcement"
    exit 1
}

Write-Host "`n== Delivery history cleanliness ==" -ForegroundColor White
$historyGateExit = 0
$historyGateStatus = "unknown"
$historyGateOutput = ""
if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
    $historyGateOutput = (& gobuildme harness clean-delivery-history --check-only --base-branch auto --json 2>&1 | Out-String)
    $historyGateExit = $LASTEXITCODE
} else {
    $wrapper = Join-Path $PSScriptRoot "gbm-harness.ps1"
    if (Test-Path $wrapper) {
        $historyGateOutput = (& $wrapper clean-delivery-history --check-only --base-branch auto --json 2>&1 | Out-String)
        $historyGateExit = $LASTEXITCODE
    } else {
        Write-Warning "Harness CLI unavailable - skipping clean-history advisory"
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
        if ($workflowMode -eq "quickfix") {
            Write-Info "Dirty delivery history detected (quickfix mode advisory only)."
        } else {
            Write-Failure "Dirty delivery history detected outside quickfix fallback."
            exit 1
        }
    } else {
        Write-Warning "Clean-history gate execution failed (status=$historyGateStatus)."
    }
}

# Worktree/task branch completeness gate: quickfix advisory, strict-lite blocking.
Write-Host "`n== Task worktree completeness ==" -ForegroundColor White
$activeTaskBranches = (& git for-each-ref --format='%(refname:short)' refs/heads/gbm/task/ 2>$null | Out-String).Trim()
if ($activeTaskBranches) {
    $activeTaskBranches -split "`n" | ForEach-Object { if ($_.Trim()) { Write-Host "  - $($_.Trim())" } }
    if ($workflowMode -eq "quickfix") {
        Write-Info "Pending gbm/task/* branches detected (quickfix advisory only)."
    } else {
        Write-Failure "Pending gbm/task/* branches detected outside quickfix fallback."
        exit 1
    }
} else {
    Write-Success "No pending gbm/task/* branches detected"
}

# Track overall status
$LintStatus = 0
$TypeStatus = 0
$TestStatus = 0
$OverallStatus = 0

# === Lint ===
Write-Host "`n== Lint ==" -ForegroundColor White
$lintScript = Join-Path $PSScriptRoot "run-lint.ps1"
if (Test-Path $lintScript) {
    try {
        & $lintScript
        if ($LASTEXITCODE -eq 0) {
            Write-Success "Lint passed"
            $LintStatus = 0
        } else {
            Write-Failure "Lint failed"
            $LintStatus = 1
            $OverallStatus = 1
        }
    } catch {
        Write-Failure "Lint failed: $_"
        $LintStatus = 1
        $OverallStatus = 1
    }
} else {
    Write-Warning "Lint script not found - skipping"
}

# === Type Check ===
Write-Host "`n== Type Check ==" -ForegroundColor White
$typeScript = Join-Path $PSScriptRoot "run-type-check.ps1"
if (Test-Path $typeScript) {
    try {
        & $typeScript
        if ($LASTEXITCODE -eq 0) {
            Write-Success "Type check passed"
            $TypeStatus = 0
        } else {
            Write-Failure "Type check failed"
            $TypeStatus = 1
            $OverallStatus = 1
        }
    } catch {
        Write-Failure "Type check failed: $_"
        $TypeStatus = 1
        $OverallStatus = 1
    }
} else {
    Write-Warning "Type check script not found - skipping"
}

# === Tests (Changed and Related Files) ===
Write-Host "`n== Tests (Changed + Related Files) ==" -ForegroundColor White

# Get base branch for comparison
$baseBranch = "main"
$gitCheckMain = git rev-parse --verify $baseBranch 2>$null
if (-not $gitCheckMain) {
    $baseBranch = "master"
    $gitCheckMaster = git rev-parse --verify $baseBranch 2>$null
    if (-not $gitCheckMaster) {
        $baseBranch = "HEAD~10"
    }
}

# Get changed files
try {
    $changedFiles = git diff --name-only "$baseBranch...HEAD" 2>$null
    if (-not $changedFiles) {
        $changedFiles = git diff --name-only HEAD~5 2>$null
    }
} catch {
    $changedFiles = @()
}

# Separate test files and source files
$testPatterns = @(
    'test_',
    '_test\.',
    '\.test\.',
    '\.spec\.',
    'tests[/\\]',
    '__tests__[/\\]'
)
$codeExtensions = @('.py', '.js', '.ts', '.jsx', '.tsx', '.go', '.rs', '.java', '.rb', '.php', '.cs', '.swift', '.kt')

$changedTestFiles = @()
$changedSourceFiles = @()
foreach ($file in $changedFiles) {
    if (-not $file) { continue }
    if (-not (Test-Path $file)) { continue }

    $isTestFile = $false
    foreach ($pattern in $testPatterns) {
        if ($file -match $pattern) {
            $changedTestFiles += $file
            $isTestFile = $true
            break
        }
    }

    if (-not $isTestFile) {
        $ext = [System.IO.Path]::GetExtension($file)
        if ($codeExtensions -contains $ext) {
            $changedSourceFiles += $file
        }
    }
}

$TestsRan = $false
$repoRoot = git rev-parse --show-toplevel 2>$null
if (-not $repoRoot) { $repoRoot = Get-Location }
Push-Location $repoRoot

function Resolve-PythonCmd {
    if (Test-Path ".venv/Scripts/python.exe") { return ".venv/Scripts/python.exe" }
    if (Test-Path ".venv/bin/python") { return ".venv/bin/python" }
    $py3 = Get-Command python3 -ErrorAction SilentlyContinue
    if ($py3) { return $py3.Source }
    $py = Get-Command python -ErrorAction SilentlyContinue
    if ($py) { return $py.Source }
    return $null
}

$pythonCmd = Resolve-PythonCmd

try {
    # === Node.js: Use --findRelatedTests for source files (jest native feature) ===
    if ((Test-Path "package.json") -and $changedSourceFiles.Count -gt 0) {
        $jsSourceFiles = $changedSourceFiles | Where-Object { $_ -match '\.(js|ts|jsx|tsx)$' }
        if ($jsSourceFiles) {
            if ((Test-Path "node_modules/.bin/jest") -or (Get-Command jest -ErrorAction SilentlyContinue)) {
                Write-Host "Finding and running tests related to changed source files..."
                $filesArg = $jsSourceFiles -join ' '
                $jestCmd = "npx jest --findRelatedTests $filesArg --passWithNoTests --maxWorkers=2"
                Invoke-Expression $jestCmd
                if ($LASTEXITCODE -eq 0) {
                    Write-Success "Related Jest tests passed"
                    $TestsRan = $true
                } else {
                    Write-Failure "Related Jest tests failed"
                    $TestStatus = 1
                    $OverallStatus = 1
                    $TestsRan = $true
                }
            }
        }
    }

    # === Python: Run tests in same package/directory as changed source files ===
    if (((Test-Path "pyproject.toml") -or (Test-Path "pytest.ini") -or (Test-Path "tests")) -and $changedSourceFiles.Count -gt 0) {
        $pySourceFiles = $changedSourceFiles | Where-Object { $_ -match '\.py$' }
        if ($pySourceFiles -and $pythonCmd) {
            & $pythonCmd -m pytest --version 2>$null | Out-Null
            if ($LASTEXITCODE -ne 0) { $pythonCmd = $null }
        }
        if ($pySourceFiles -and $pythonCmd) {
            $relatedTestDirs = @()
            foreach ($srcFile in $pySourceFiles) {
                $srcDir = Split-Path $srcFile -Parent
                $srcName = [System.IO.Path]::GetFileNameWithoutExtension($srcFile)

                # Look for test file in tests/ mirroring src structure
                if (Test-Path "tests/$srcDir") {
                    $relatedTestDirs += "tests/$srcDir"
                } elseif (Test-Path "tests") {
                    # Try to find test_<name>.py
                    $potentialTest = Get-ChildItem -Path "tests" -Recurse -Filter "test_$srcName.py" -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($potentialTest) { $relatedTestDirs += $potentialTest.FullName }
                }
                # Also check for test file in same directory
                $sameDir = "$srcDir/test_$srcName.py"
                if (Test-Path $sameDir) { $relatedTestDirs += $sameDir }
            }

            $relatedTestDirs = $relatedTestDirs | Sort-Object -Unique
            if ($relatedTestDirs.Count -gt 0) {
                Write-Host "Running tests related to changed Python source files..."
                & $pythonCmd -m pytest @relatedTestDirs --maxfail=3 -q 2>$null
                if ($LASTEXITCODE -eq 0) {
                    Write-Success "Related Python tests passed"
                    $TestsRan = $true
                } else {
                    Write-Failure "Related Python tests failed"
                    $TestStatus = 1
                    $OverallStatus = 1
                    $TestsRan = $true
                }
            }
        }
    }

    # === Go: Run tests in packages containing changed source files ===
    if ((Test-Path "go.mod") -and $changedSourceFiles.Count -gt 0) {
        $goSourceFiles = $changedSourceFiles | Where-Object { ($_ -match '\.go$') -and ($_ -notmatch '_test\.go$') }
        if ($goSourceFiles) {
            Write-Host "Running tests for packages with changed Go source files..."
            $packages = $goSourceFiles | ForEach-Object { "./" + (Split-Path $_ -Parent) } | Sort-Object -Unique
            $packagesArg = $packages -join ' '
            $goCmd = "go test $packagesArg -count=1 -v"
            Invoke-Expression $goCmd 2>$null
            if ($LASTEXITCODE -eq 0) {
                Write-Success "Related Go tests passed"
                $TestsRan = $true
            } else {
                Write-Failure "Related Go tests failed"
                $TestStatus = 1
                $OverallStatus = 1
                $TestsRan = $true
            }
        }
    }

    # === Also run any changed test files directly ===
    if ($changedTestFiles.Count -gt 0) {
        Write-Host "Also running directly changed test files..."
        foreach ($tf in $changedTestFiles) {
            Write-Host "  - $tf"
        }

        # Python (pytest)
        if ((Test-Path "pyproject.toml") -or (Test-Path "pytest.ini") -or (Test-Path "tests")) {
            $pyTestFiles = $changedTestFiles | Where-Object { $_ -match '\.py$' }
            if ($pyTestFiles -and $pythonCmd) {
                & $pythonCmd -m pytest --version 2>$null | Out-Null
                if ($LASTEXITCODE -ne 0) { $pythonCmd = $null }
            }
            if ($pyTestFiles -and $pythonCmd) {
                Write-Host "Running pytest on changed test files..."
                & $pythonCmd -m pytest @pyTestFiles --maxfail=3 -q
                if ($LASTEXITCODE -eq 0) {
                    Write-Success "Python tests passed"
                    $TestsRan = $true
                } else {
                    Write-Failure "Python tests failed"
                    $TestStatus = 1
                    $OverallStatus = 1
                    $TestsRan = $true
                }
            }
        }

        # Node.js (jest/vitest)
        if (Test-Path "package.json") {
            $jsTestFiles = $changedTestFiles | Where-Object { $_ -match '\.(js|ts|jsx|tsx)$' }
            if ($jsTestFiles) {
                Write-Host "Running Node tests on changed test files..."
                $filesArg = $jsTestFiles -join ' '

                # Try jest first
                if ((Test-Path "node_modules/.bin/jest") -or (Get-Command jest -ErrorAction SilentlyContinue)) {
                    $jestCmd = "npx jest $filesArg --passWithNoTests --maxWorkers=2"
                    Invoke-Expression $jestCmd
                    if ($LASTEXITCODE -eq 0) {
                        Write-Success "Jest tests passed"
                        $TestsRan = $true
                    } else {
                        Write-Failure "Jest tests failed"
                        $TestStatus = 1
                        $OverallStatus = 1
                        $TestsRan = $true
                    }
                }
                # Try vitest
                elseif ((Test-Path "node_modules/.bin/vitest") -or (Get-Command vitest -ErrorAction SilentlyContinue)) {
                    $vitestCmd = "npx vitest run $filesArg"
                    Invoke-Expression $vitestCmd
                    if ($LASTEXITCODE -eq 0) {
                        Write-Success "Vitest tests passed"
                        $TestsRan = $true
                    } else {
                        Write-Failure "Vitest tests failed"
                        $TestStatus = 1
                        $OverallStatus = 1
                        $TestsRan = $true
                    }
                }
                # Fallback: npm test
                elseif (Get-Command npm -ErrorAction SilentlyContinue) {
                    Write-Host "Using npm test (may run full suite)..."
                    npm test --if-present 2>$null
                    if ($LASTEXITCODE -eq 0) {
                        Write-Success "npm test passed"
                        $TestsRan = $true
                    } else {
                        Write-Failure "npm test failed"
                        $TestStatus = 1
                        $OverallStatus = 1
                        $TestsRan = $true
                    }
                }
            }
        }

        # Go
        if (Test-Path "go.mod") {
            $goTestFiles = $changedTestFiles | Where-Object { $_ -match '_test\.go$' }
            if ($goTestFiles) {
                Write-Host "Running go test on changed test packages..."
                $packages = $goTestFiles | ForEach-Object { "./" + (Split-Path $_ -Parent) } | Sort-Object -Unique
                $packagesArg = $packages -join ' '
                $goCmd = "go test $packagesArg -count=1 -v"
                Invoke-Expression $goCmd
                if ($LASTEXITCODE -eq 0) {
                    Write-Success "Go tests passed"
                    $TestsRan = $true
                } else {
                    Write-Failure "Go tests failed"
                    $TestStatus = 1
                    $OverallStatus = 1
                    $TestsRan = $true
                }
            }
        }

        # Rust
        if (Test-Path "Cargo.toml") {
            $rustTestFiles = $changedTestFiles | Where-Object { $_ -match '\.rs$' }
            if ($rustTestFiles) {
                Write-Host "Running cargo test..."
                cargo test --quiet
                if ($LASTEXITCODE -eq 0) {
                    Write-Success "Rust tests passed"
                    $TestsRan = $true
                } else {
                    Write-Failure "Rust tests failed"
                    $TestStatus = 1
                    $OverallStatus = 1
                    $TestsRan = $true
                }
            }
        }
    }

    # === Warning if no tests ran ===
    if (-not $TestsRan) {
        if ($changedSourceFiles.Count -gt 0) {
            Write-Warning "Source files changed but no related tests found"
            Write-Host "    Changed source files:"
            $changedSourceFiles | Select-Object -First 5 | ForEach-Object { Write-Host "      - $_" }
            Write-Warning "Consider adding tests or running full test suite manually"
        } else {
            Write-Host "No source or test files changed - skipping test run"
        }
        $TestStatus = 0
    }
} finally {
    Pop-Location
}

# Proof-of-truth gate — quickfix-only fallback when strict-lite delegation is unavailable.
Write-Host "`n== Proof-of-truth gate (advisory) ==" -ForegroundColor White
if ($workflowMode -eq "quickfix") {
    Write-Info "Skipped (quickfix mode - proof-of-truth is full-mode only)"
} elseif (Get-Command gobuildme -ErrorAction SilentlyContinue) {
    $proofOutput = ""
    $proofExit = 0
    try {
        $proofOutput = (& gobuildme governance run --gate proof_of_truth_gate --json --workflow-mode $workflowMode 2>&1 | Out-String)
        $proofExit = $LASTEXITCODE
    } catch {
        $proofExit = 1
    }
    if ($proofExit -ne 0) {
        Write-Failure "Proof-of-truth failed outside quickfix fallback."
        if ($proofOutput) { Write-Host $proofOutput.TrimEnd() }
        exit 1
    } else {
        Write-Success "Proof-of-truth gate passed"
    }
} else {
    Write-Warning "Skipped (gobuildme CLI not available)"
}

# === Summary ===
Write-Header "Summary"

if ($LintStatus -eq 0) { Write-Host "  Lint:       " -NoNewline; Write-Success "Passed" }
else { Write-Host "  Lint:       " -NoNewline; Write-Failure "Failed" }

if ($TypeStatus -eq 0) { Write-Host "  Type check: " -NoNewline; Write-Success "Passed" }
else { Write-Host "  Type check: " -NoNewline; Write-Failure "Failed" }

if ($TestStatus -eq 0) { Write-Host "  Tests:      " -NoNewline; Write-Success "Passed" }
else { Write-Host "  Tests:      " -NoNewline; Write-Failure "Failed" }

Write-Host ""
if ($OverallStatus -eq 0) {
    Write-Success "Lite preflight passed - ready to push"
    exit 0
} else {
    Write-Failure "Lite preflight failed - fix issues before pushing"
    exit 1
}
