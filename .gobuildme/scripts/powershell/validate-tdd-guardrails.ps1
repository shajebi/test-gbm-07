<#
.SYNOPSIS
    Validate TDD guardrails during implementation/review.

.DESCRIPTION
    Detects suspicious test-only changes and assertion-only edits, then enforces
    mode behavior from config.yaml workflow_enforcement.tdd_mode
    (with legacy manifest and constitution fallback for backward compatibility):
      - off: skip
      - warn: advisory
      - batched: slice-bound evidence mode; this script treats diff heuristics as advisory
      - strict: block

    Exit codes:
      0 - PASS / WARN / SKIP
      1 - BLOCK (strict violation)

.PARAMETER Phase
    Workflow phase label for output (implement|review). Default: implement

.PARAMETER Mode
    Optional override for tdd mode (off|warn|batched|strict)

.PARAMETER Base
    Optional base branch override for merge-base resolution
#>

[CmdletBinding()]
param(
    [ValidateSet("implement", "review")]
    [string]$Phase = "implement",
    [string]$Mode,
    [string]$Base
)

$ErrorActionPreference = "Stop"

function Get-TddMode {
    param([string]$ModeOverride)

    if ($ModeOverride) {
        switch ($ModeOverride.ToLowerInvariant()) {
            "off" { return "off" }
            "warn" { return "warn" }
            "batched" { return "batched" }
            "strict" { return "strict" }
        }
    }

    $constitutionPath = $null
    $manifestPath = $null
    $resolvedMode = $null
    try {
        $common = Join-Path $PSScriptRoot "common.ps1"
        if (Test-Path $common) {
            . $common
            if (Get-Command Get-ConstitutionPath -ErrorAction SilentlyContinue) {
                $constitutionPath = Get-ConstitutionPath
            }
        }
    } catch {
        # Fall back to local path below
    }

    if (-not $constitutionPath -or -not $manifestPath) {
        $gitRoot = git rev-parse --show-toplevel 2>$null
        if ($LASTEXITCODE -eq 0 -and $gitRoot) {
            if (-not $constitutionPath) {
                $constitutionPath = if (Test-Path (Join-Path $gitRoot ".gobuildme/policies/constitution.md")) {
                    Join-Path $gitRoot ".gobuildme/policies/constitution.md"
                } else {
                    Join-Path $gitRoot ".gobuildme/memory/constitution.md"
                }
            }
            $manifestPath = Join-Path $gitRoot ".gobuildme/manifest.json"
        }
    }

    try {
        $configMode = Read-WorkflowEnforcementValue -Key "tdd_mode" -DefaultValue ""
        if ($configMode -in @("off", "warn", "batched", "strict")) {
            $resolvedMode = $configMode
        }
    } catch {
        # Continue to legacy manifest fallback.
    }

    if ((-not $resolvedMode) -and $manifestPath -and (Test-Path $manifestPath)) {
        try {
            $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
            $wf = $manifest.workflow_enforcement
            if ($wf -and $wf.tdd_mode) {
                $candidate = "$($wf.tdd_mode)".ToLowerInvariant()
                if ($candidate -in @("off", "warn", "batched", "strict")) {
                    $resolvedMode = $candidate
                }
            }
        } catch {
            # Continue to constitution fallback.
        }
    }

    if (-not $resolvedMode -and $constitutionPath -and (Test-Path $constitutionPath)) {
        $content = Get-Content $constitutionPath -Raw -ErrorAction SilentlyContinue
        if ($content -match '(?m)^\s*tdd_mode:\s*["'']?([A-Za-z0-9_-]+)["'']?(?:\s*#.*)?\s*$') {
            $m = $Matches[1].ToLowerInvariant()
            if ($m -in @("off", "warn", "batched", "strict")) {
                $resolvedMode = $m
            }
        }
    }

    if ($resolvedMode) {
        return $resolvedMode
    }
    return "strict"
}

function Get-DefaultBranch {
    param([string]$BaseOverride)

    if ($BaseOverride) { return $BaseOverride }

    $originHead = git symbolic-ref refs/remotes/origin/HEAD 2>$null
    if ($LASTEXITCODE -eq 0 -and $originHead) {
        return ($originHead -replace '^refs/remotes/origin/', '')
    }

    foreach ($candidate in @("main", "master", "develop", "dev", "staging", "production", "prod")) {
        git show-ref --verify --quiet "refs/remotes/origin/$candidate" 2>$null
        if ($LASTEXITCODE -eq 0) { return $candidate }
        git show-ref --verify --quiet "refs/heads/$candidate" 2>$null
        if ($LASTEXITCODE -eq 0) { return $candidate }
    }

    return $null
}

function Is-TestFile {
    param([string]$Path)
    return ($Path -match '(^|/)(tests?|__tests__)/' -or
            $Path -match '\.(test|spec)\.(ts|tsx|js|jsx|py|java|go|rb|rs|php|cs)$' -or
            $Path -match '_test\.(go|py|rb|rs|php)$' -or
            $Path -match 'Test\.(java|cs)$')
}

function Is-DocumentationFile {
    param([string]$Path)
    return ($Path -match '(^|/)(docs?|documentation)/' -or
            $Path -match '\.(md|mdx|rst|txt|adoc)$' -or
            $Path -match '(^|/)(README|CHANGELOG|LICENSE)(\.[^/]+)?$')
}

function Is-SpecOrContractFile {
    param([string]$Path)
    return ($Path -match '(^|/)(request\.md|spec\.md|plan\.md|ADR-[^/]+\.md)$' -or
            $Path -match '(^|/)(openapi|swagger)\.(yaml|yml|json)$' -or
            $Path -match '\.proto$' -or
            $Path -match '\.graphql$' -or
            $Path -match '(^|/)(types|interfaces|contracts)/')
}

# Repo guard
git rev-parse --is-inside-work-tree *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Output "SKIP:no_git"
    exit 0
}

$tddMode = Get-TddMode -ModeOverride $Mode
if ($tddMode -eq "off") {
    Write-Output "SKIP:mode_off:phase=$Phase"
    exit 0
}

$defaultBranch = Get-DefaultBranch -BaseOverride $Base
$mergeBase = $null
if ($defaultBranch) {
    $mergeBase = git merge-base "origin/$defaultBranch" HEAD 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $mergeBase) {
        $mergeBase = git merge-base "$defaultBranch" HEAD 2>$null
        if ($LASTEXITCODE -ne 0) {
            $mergeBase = $null
        }
    }
}

if (-not $mergeBase -and $Phase -eq "review") {
    if ($tddMode -eq "strict") {
        Write-Output "BLOCK:tdd_guardrail:phase=$Phase:mode=$tddMode:reason=no_merge_base"
        Write-Output "Cannot determine merge base in strict review mode."
        exit 1
    }
    Write-Output "WARN:tdd_guardrail:phase=$Phase:mode=$tddMode:reason=no_merge_base"
    Write-Output "Proceeding with partial validation against working tree only."
}

$changed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)

if ($mergeBase) {
    $branchFiles = git diff --name-only "$mergeBase..HEAD" 2>$null
    foreach ($f in ($branchFiles -split "`n")) {
        if ($f) { [void]$changed.Add($f.Trim()) }
    }
}

$unstaged = git diff --name-only 2>$null
foreach ($f in ($unstaged -split "`n")) {
    if ($f) { [void]$changed.Add($f.Trim()) }
}

$staged = git diff --cached --name-only 2>$null
foreach ($f in ($staged -split "`n")) {
    if ($f) { [void]$changed.Add($f.Trim()) }
}

$untracked = git ls-files --others --exclude-standard 2>$null
foreach ($f in ($untracked -split "`n")) {
    if ($f) { [void]$changed.Add($f.Trim()) }
}

$changedFiles = @($changed | Where-Object { $_ -and $_.Trim() -ne "" } | Sort-Object)
if ($changedFiles.Count -eq 0) {
    Write-Output "PASS:tdd_guardrail:phase=$Phase:mode=$tddMode:no_changes"
    exit 0
}

$testFiles = @()
$implFiles = @()
$specFiles = @()

foreach ($f in $changedFiles) {
    if (Is-TestFile -Path $f) {
        $testFiles += $f
    } elseif (-not (Is-DocumentationFile -Path $f)) {
        # Only count non-doc files as implementation changes for review
        # heuristics so doc-only edits cannot bypass strict test-only checks.
        $implFiles += $f
    }
    if (Is-SpecOrContractFile -Path $f) { $specFiles += $f }
}

$hasSpecChange = $specFiles.Count -gt 0

$assertionOnly = $false
if ($testFiles.Count -gt 0) {
    $diffText = ""

    if ($mergeBase) {
        $diffText += (git diff -U0 "$mergeBase..HEAD" -- $testFiles 2>$null) + "`n"
    }
    $diffText += (git diff -U0 -- $testFiles 2>$null) + "`n"
    $diffText += (git diff --cached -U0 -- $testFiles 2>$null) + "`n"

    $addedAssertions = @($diffText -split "`n" | Where-Object {
        $_ -match '^\+[^+].*(toBe\(|toEqual\(|toContain\(|toMatch\(|assertEqual\(|assertEquals\(|assertThat\(|expect\(|assert\s)'
    })
    $removedAssertions = @($diffText -split "`n" | Where-Object {
        $_ -match '^\-[^-].*(toBe\(|toEqual\(|toContain\(|toMatch\(|assertEqual\(|assertEquals\(|assertThat\(|expect\(|assert\s)'
    })
    $structural = @($diffText -split "`n" | Where-Object {
        $_ -match '^[+-][^+-].*(\b(it|test|describe|context|scenario)\s*\(|def\s+test_|func\s+Test|class\s+Test|beforeEach\(|afterEach\(|@pytest\.mark)'
    })

    if ($addedAssertions.Count -gt 0 -and $removedAssertions.Count -gt 0 -and $structural.Count -eq 0) {
        $assertionOnly = $true
    }
}

$reasons = @()
if ($Phase -eq "review" -and $testFiles.Count -gt 0 -and $implFiles.Count -eq 0 -and -not $hasSpecChange) {
    $reasons += "test_files_changed_without_implementation_or_spec"
}
if ($assertionOnly -and -not $hasSpecChange) {
    $reasons += "assertion_value_changes_without_spec_contract_update"
}

if ($reasons.Count -eq 0) {
    if (-not $mergeBase) {
        Write-Output "PASS:tdd_guardrail:phase=$Phase:mode=$tddMode:partial_validation_no_merge_base"
    } else {
        Write-Output "PASS:tdd_guardrail:phase=$Phase:mode=$tddMode"
    }
    exit 0
}

$reasonStr = ($reasons -join ",")
if ($tddMode -eq "strict") {
    Write-Output "BLOCK:tdd_guardrail:phase=$Phase:mode=$tddMode:reasons=$reasonStr"
    if ($testFiles.Count -gt 0) {
        Write-Output ("Test files: " + ($testFiles -join " "))
    }
    if (-not $hasSpecChange) {
        Write-Output "No spec/contract changes detected."
    }
    exit 1
}

Write-Output "WARN:tdd_guardrail:phase=$Phase:mode=$tddMode:reasons=$reasonStr"
if ($testFiles.Count -gt 0) {
    Write-Output ("Test files: " + ($testFiles -join " "))
}
if (-not $hasSpecChange) {
    Write-Output "No spec/contract changes detected. Document rationale or revert test edits."
}
exit 0
